import AppKit

/// 全局视觉常量。改 token 等于改设计系统。
///
/// 两套体系：
/// - `Glass`：截图 / 录屏 HUD（工具栏 / 徽章 / Toast / 录制面板 / 权限引导气泡）——
///   强制 darkAqua 深色毛玻璃 + 连续圆角 + 1px 内描边，确保浅/深色系统与任意屏底之上皆清晰可读。
/// - `Layout`：设置窗 / 欢迎窗的尺寸、圆角、间距与字号体系，颜色全部使用系统动态色，
///   自动跟随明暗模式与用户强调色偏好。
enum Glass {
    // 圆角
    static let radiusToolbar: CGFloat = 11
    static let radiusButton: CGFloat = 6
    static let radiusBadge: CGFloat = 7
    static let radiusCard: CGFloat = 12

    // 内描边
    static let strokeWidth: CGFloat = 1.0
    static let strokeColor = NSColor.white.withAlphaComponent(0.15)

    // 阴影
    static let shadowColor = NSColor.black.withAlphaComponent(0.38)
    static let shadowRadius: CGFloat = 14
    static let shadowOffset = CGSize(width: 0, height: -3)

    // 按钮态：无描边、纯填充
    static let hoverFill = NSColor.white.withAlphaComponent(0.12)
    // 按下态：比选中稍亮即可，过亮会在按一下时显眼地"闪一下"
    static let pressedFill = NSColor.white.withAlphaComponent(0.20)

    // 间距
    static let buttonSize: CGFloat = 28
    static let groupSpacing: CGFloat = 4
    static let sectionSpacing: CGFloat = 8
    static let separatorAlpha: CGFloat = 0.16

    // 动画
    static let animDuration: CFTimeInterval = 0.14

    static func separator(height: CGFloat) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.white.withAlphaComponent(separatorAlpha).cgColor
        view.translatesAutoresizingMaskIntoConstraints = false
        view.widthAnchor.constraint(equalToConstant: 1).isActive = true
        view.heightAnchor.constraint(equalToConstant: height).isActive = true
        return view
    }
}

/// 设置窗 / 欢迎窗共用的布局体系：统一边距、分组卡片、行高与字号。
enum Layout {
    /// 设置窗侧边栏宽度。
    static let sidebarWidth: CGFloat = 204
    /// 内容区左右/底部边距。
    static let contentInset: CGFloat = 24
    /// 分组卡片圆角与内边距（对标 macOS System Settings 内嵌分组）。
    static let cardCornerRadius: CGFloat = 10
    static let cardPaddingX: CGFloat = 14
    /// 单行设置高度（仅标题）。
    static let rowHeight: CGFloat = 42
    /// 带副标题说明的设置行高度。
    static let subtitleRowHeight: CGFloat = 52
    /// 分区之间的垂直间距。
    static let sectionGap: CGFloat = 18
    /// 分区标题与下方分组卡片的间距。
    static let sectionTitleGap: CGFloat = 6

    /// 页面大标题。
    static let titleFont = NSFont.systemFont(ofSize: 20, weight: .semibold)
    /// 页面副标题 / 说明文字。
    static let subtitleFont = NSFont.systemFont(ofSize: 12)
    /// 分区标题。
    static let sectionFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
    /// 行主标签。
    static let rowFont = NSFont.systemFont(ofSize: 13, weight: .regular)
    /// 行次级说明文字。
    static let rowDetailFont = NSFont.systemFont(ofSize: 11, weight: .regular)
}

enum LineWidthLevel: CGFloat, CaseIterable {
    case thin = 1.5
    case medium = 3.0
    case thick = 5.5

    var label: String {
        switch self {
        case .thin: return "细"
        case .medium: return "中"
        case .thick: return "粗"
        }
    }

    var dotSize: CGFloat {
        switch self {
        case .thin: return 5
        case .medium: return 9
        case .thick: return 13
        }
    }
}

enum AnnotationPalette {
    /// 调色板：黑色置首，覆盖浅色截图（白底文档/网页）的标注需求；
    /// 白色保留以适配深色截图。
    static let colors: [NSColor] = [
        NSColor.black,
        NSColor(srgbRed: 1.00, green: 0.27, blue: 0.27, alpha: 1.0), // 红
        NSColor(srgbRed: 1.00, green: 0.78, blue: 0.18, alpha: 1.0), // 黄
        NSColor(srgbRed: 0.31, green: 0.84, blue: 0.42, alpha: 1.0), // 绿
        NSColor(srgbRed: 0.30, green: 0.65, blue: 1.00, alpha: 1.0), // 蓝
        NSColor.white,
    ]
}
