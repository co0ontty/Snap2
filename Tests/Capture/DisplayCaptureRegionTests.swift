import AppKit
import ScreenCaptureKit

@main
struct DisplayCaptureRegionTests {
    private static let markerSize = CGSize(width: 96, height: 64)

    @MainActor
    static func main() async {
        testGeometry()
        if CommandLine.arguments.contains("--live") {
            do {
                try await testLiveCapture()
            } catch {
                fputs("FAIL: \(error.localizedDescription)\n", stderr)
                exit(1)
            }
        }
    }

    private static func testGeometry() {
        let local = CGRect(x: 100.5, y: 40, width: 320, height: 180)
        let layouts: [(String, CGPoint, CGSize, CGFloat)] = [
            ("main", .zero, CGSize(width: 1920, height: 1080), 1),
            ("right / bottom offset", CGPoint(x: 1920, y: -360), CGSize(width: 3440, height: 1440), 1),
            ("left / Retina", CGPoint(x: -1440, y: 150), CGSize(width: 1440, height: 900), 2),
            ("above", CGPoint(x: 180, y: 1080), CGSize(width: 1920, height: 1200), 1),
            ("below / Retina", CGPoint(x: -180, y: -900), CGSize(width: 1440, height: 900), 2),
        ]
        for (name, origin, size, scale) in layouts {
            let frame = CGRect(origin: origin, size: size)
            let selection = local.offsetBy(dx: origin.x, dy: origin.y)
            let result = DisplayCaptureRegion(selectionOnScreen: selection, screenFrame: frame, backingScale: scale)
            let expected = CGRect(x: local.minX, y: size.height - 220, width: 320, height: 180)
            precondition(result?.sourceRect == expected, "\(name): sourceRect 位置错误")
            precondition(result?.pixelWidth == Int(320 * scale) && result?.pixelHeight == Int(180 * scale),
                         "\(name): 输出像素尺寸错误")
            print("坐标 / 尺寸：\(name) ✓")
        }

        let frame = CGRect(x: -100, y: 200, width: 100, height: 80)
        let spanning = DisplayCaptureRegion(selectionOnScreen: CGRect(x: -115, y: 260, width: 45, height: 30),
                                            screenFrame: frame, backingScale: 2)
        precondition(spanning?.sourceRect == CGRect(x: 0, y: 0, width: 30, height: 20))
        precondition(spanning?.pixelWidth == 60 && spanning?.pixelHeight == 40)
        for invalid in [CGRect(x: 0, y: 210, width: 10, height: 10),
                        CGRect(x: -80, y: 210, width: 0, height: 10),
                        CGRect(x: -80, y: 210, width: 0.1, height: 10)] {
            precondition(DisplayCaptureRegion(selectionOnScreen: invalid, screenFrame: frame, backingScale: 2) == nil)
        }
        print("跨屏裁切 / 无有效像素的选区 ✓")
    }

    /// 只捕获测试窗口，不保存任何屏幕内容，不请求权限。每块屏各验证四个实际像素。
    @MainActor
    private static func testLiveCapture() async throws {
        guard CGPreflightScreenCaptureAccess() else {
            print("SKIP: 当前运行宿主没有录屏权限。")
            exit(77)
        }
        _ = NSApplication.shared
        let screens = NSScreen.screens
        precondition(!screens.isEmpty, "没有可测试的显示器")
        if screens.count == 1 {
            print("当前仅有一块屏；多屏实测需要连接副屏。")
        }
        for screen in screens {
            // 刻意避开屏幕中心，让 Y 轴方向写反时也无法偶然通过。
            let frame = CGRect(x: screen.frame.minX + screen.frame.width / 3,
                               y: screen.frame.minY + screen.frame.height / 4, width: 160, height: 120)
            let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.level = .floating
            window.hasShadow = false
            window.contentView = MarkerView(frame: CGRect(origin: .zero, size: frame.size))
            window.orderFrontRegardless()
            defer { window.orderOut(nil) }
            window.displayIfNeeded()

            let (display, marker) = try await waitForMarker(window, on: screen)
            guard let view = window.contentView else {
                throw TestFailure("\(screen.localizedName): 缺少测试视图")
            }
            let selectionOnScreen = window.convertToScreen(view.convert(markerRect(in: view.bounds), to: nil))
            guard let region = DisplayCaptureRegion(selectionOnScreen: selectionOnScreen,
                                                    screenFrame: screen.frame,
                                                    backingScale: screen.backingScaleFactor) else {
                throw TestFailure("\(screen.localizedName): 测试选区无效")
            }
            let filter = SCContentFilter(display: display, including: [marker])
            let config = SCStreamConfiguration()
            config.sourceRect = region.sourceRect
            config.width = region.pixelWidth
            config.height = region.pixelHeight
            config.scalesToFit = false
            config.showsCursor = false
            config.pixelFormat = kCVPixelFormatType_32BGRA
            config.colorSpaceName = CGColorSpace.displayP3

            let frameImage = try await ScreenImageCapture.captureStreamImage(contentFilter: filter, configuration: config)
            try verifyMarker(frameImage, region: region, context: "\(screen.localizedName) SCStream")
            if #available(macOS 14.0, *) {
                let screenshot = try await ScreenImageCapture.captureImage(contentFilter: filter, configuration: config)
                try verifyMarker(screenshot, region: region, context: "\(screen.localizedName) 截图兜底")
            }
        }
    }

    @MainActor
    private static func waitForMarker(_ window: NSWindow, on screen: NSScreen) async throws -> (SCDisplay, SCWindow) {
        let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        // orderFront 返回时，WindowServer 可能还没把新窗口发布到共享列表。
        for _ in 0..<20 {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            if let display = content.displays.first(where: { $0.displayID == displayID }),
               let marker = content.windows.first(where: { Int($0.windowID) == window.windowNumber }) {
                return (display, marker)
            }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        throw TestFailure("\(screen.localizedName): 找不到显示器或测试窗口")
    }

    private static func markerRect(in bounds: CGRect) -> CGRect {
        CGRect(x: bounds.midX - markerSize.width / 2, y: bounds.midY - markerSize.height / 2,
               width: markerSize.width, height: markerSize.height)
    }

    private final class MarkerView: NSView {
        override func draw(_ dirtyRect: NSRect) {
            NSColor.white.setFill()
            bounds.fill()
            let marker = markerRect(in: bounds)
            let w = marker.width / 2, h = marker.height / 2
            let colors: [(CGFloat, CGFloat, CGFloat)] = [(1, 0, 0), (0, 1, 0), (0, 0, 1), (1, 1, 0)]
            for (i, (r, g, b)) in colors.enumerated() {
                NSColor(srgbRed: r, green: g, blue: b, alpha: 1).setFill()
                CGRect(x: marker.minX + CGFloat(i % 2) * w, y: marker.maxY - CGFloat(i / 2 + 1) * h,
                       width: w, height: h).fill()
            }
        }
    }

    private static func verifyMarker(_ image: CGImage, region: DisplayCaptureRegion, context: String) throws {
        guard image.width == region.pixelWidth, image.height == region.pixelHeight else {
            throw TestFailure("\(context): 输出尺寸不匹配")
        }
        let bitmap = NSBitmapImageRep(cgImage: image)
        let expected: [String] = ["red", "green", "blue", "yellow"]
        // 在四角各向内 3 像素（避开抗锯齿）。录到白色边框或别处会失败，不只检查画布尺寸。
        for (i, expectedColor) in expected.enumerated() {
            let x = i % 2 == 0 ? 3 : image.width - 4
            let y = i / 2 == 0 ? 3 : image.height - 4
            let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)
            guard let color, markerColor(color) == expectedColor else {
                throw TestFailure("\(context): 第 \(i + 1) 角颜色不匹配：\(String(describing: color))")
            }
        }
        print("\(context)：\(image.width)×\(image.height)，四角像素匹配 ✓")
    }

    private static func markerColor(_ color: NSColor) -> String? {
        // 比较通道差值，容忍不同显示器配置文件的颜色转换。
        let r = color.redComponent, g = color.greenComponent, b = color.blueComponent
        if min(r, g) - b > 0.25, abs(r - g) < 0.25 { return "yellow" }
        if r - max(g, b) > 0.25 { return "red" }
        if g - max(r, b) > 0.25 { return "green" }
        if b - max(r, g) > 0.25 { return "blue" }
        return nil
    }

    private struct TestFailure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }
}
