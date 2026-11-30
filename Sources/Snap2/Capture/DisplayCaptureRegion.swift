import CoreGraphics

/// 从 AppKit 全局屏幕坐标（点，左下原点）转换为目标显示器的 SCStream 裁切区域（点，左上原点）。
struct DisplayCaptureRegion {
    let sourceRect: CGRect
    let pixelWidth: Int
    let pixelHeight: Int

    init?(selectionOnScreen: CGRect, screenFrame: CGRect, backingScale: CGFloat) {
        // 拖拽或缩放可以越过屏幕边缘；只取用户所选显示器内的部分。
        let clipped = selectionOnScreen.intersection(screenFrame)
        guard !clipped.isEmpty else { return nil }
        let width = Int((clipped.width * backingScale).rounded())
        let height = Int((clipped.height * backingScale).rounded())
        guard width > 0, height > 0 else { return nil }

        sourceRect = CGRect(x: clipped.minX - screenFrame.minX,
                            y: screenFrame.maxY - clipped.maxY,
                            width: clipped.width,
                            height: clipped.height)
        pixelWidth = width
        pixelHeight = height
    }
}
