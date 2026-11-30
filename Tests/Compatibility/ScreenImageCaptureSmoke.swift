import AppKit
import CoreVideo
import ScreenCaptureKit

/// 不请求权限、不落盘屏幕内容；在新系统上强制验证 macOS 12.3–13.x 使用的 SCStream 路径。
@main
struct ScreenImageCaptureSmoke {
    @MainActor
    static func main() async throws {
        guard CGPreflightScreenCaptureAccess() else {
            print("SKIP: 当前运行宿主没有屏幕录制权限；未弹出授权请求。")
            exit(77)
        }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first else {
            fatalError("没有可测试的显示器")
        }
        let ownApps = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])

        // 与业务一致：BGRA / Display P3 / 无鼠标，只抓很小的一块且不保存画面。
        func configuration() -> SCStreamConfiguration {
            let config = SCStreamConfiguration()
            config.sourceRect = CGRect(x: 0, y: 0, width: 160, height: 80)
            config.width = 320
            config.height = 160
            config.scalesToFit = false
            config.showsCursor = false
            config.colorSpaceName = CGColorSpace.displayP3
            config.pixelFormat = kCVPixelFormatType_32BGRA
            return config
        }

        // 连续启动/关闭可暴露 continuation、输出对象生命周期和流未释放的问题。
        for attempt in 1...3 {
            let image = try await ScreenImageCapture.captureStreamImage(contentFilter: filter,
                                                                         configuration: configuration())
            precondition(image.width == 320 && image.height == 160, "旧系统捕获尺寸不符")
            precondition(image.colorSpace?.name == CGColorSpace.displayP3, "旧系统捕获丢失 P3 色彩空间")
            print("SCStream 首帧 #\(attempt): 320×160 / Display P3 ✓")
        }
        let image = try await ScreenImageCapture.captureImage(contentFilter: filter,
                                                               configuration: configuration())
        precondition(image.width == 320 && image.height == 160, "默认捕获路径尺寸不符")
        print("默认系统分支: 320×160 ✓")
    }
}
