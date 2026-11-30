import AppKit

// MARK: - 外观感知容器
//
// CALayer 的 cgColor 是快照，不会随 effectiveAppearance 重算。给需要"切换明暗时
// 自动重设 layer 颜色"的 NSView 统一的基类与分组卡片组件，避免每处复制 refresh 逻辑。

/// 坐标系自上而下的 NSView，用作 NSScrollView.documentView 确保内容严格顶对齐。
final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// 监听 effectiveAppearance 变化的轻量 NSView。
/// 把"读取动态 NSColor 并刷到 layer"的代码放到 `apply` 闭包里。
final class AppearanceAwareView: NSView {
    private let apply: (NSView) -> Void

    init(apply: @escaping (NSView) -> Void) {
        self.apply = apply
        super.init(frame: .zero)
        wantsLayer = true
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }

    private func refresh() {
        effectiveAppearance.performAsCurrentDrawingAppearance { apply(self) }
    }
}

/// 1px 分隔线，颜色用系统 `separatorColor` 并跟随明暗。
final class AppearanceAwareDivider: NSView {
    private let alphaMultiplier: CGFloat

    init(alpha: CGFloat = 1.0) {
        self.alphaMultiplier = alpha
        super.init(frame: .zero)
        wantsLayer = true
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }

    private func refresh() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.separatorColor
                .withAlphaComponent(NSColor.separatorColor.alphaComponent * alphaMultiplier)
                .cgColor
        }
    }
}

/// macOS 原生风格内嵌分组卡片（对标系统设置 Grouped Form）：
/// 浅色模式下用极净微抬升白底 + 柔和边框；深色模式下用极轻半透白层 + 细腻 1px 描边，
/// 避免 quaternaryLabelColor 在深色模式下发灰浑浊。
final class GroupedCardView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = Layout.cardCornerRadius
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }

    private func refresh() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            if isDark {
                layer?.backgroundColor = NSColor.white.withAlphaComponent(0.045).cgColor
                layer?.borderColor = NSColor.white.withAlphaComponent(0.09).cgColor
            } else {
                layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
                layer?.borderColor = NSColor.black.withAlphaComponent(0.08).cgColor
            }
        }
    }
}

/// 柔和的圆角方徽章（用于设置项、欢迎页功能的 SF Symbol 图标承载）。
final class TintedIconBadge: NSView {
    private let iconView = NSImageView()
    private let tintColor: NSColor

    init(symbol: String,
         tint: NSColor = .controlAccentColor,
         size: CGFloat = 32,
         symbolPointSize: CGFloat = 15,
         cornerRadius: CGFloat = 8)
    {
        self.tintColor = tint
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = cornerRadius
        layer?.cornerCurve = .continuous

        if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
            iconView.image = img.withSymbolConfiguration(
                NSImage.SymbolConfiguration(pointSize: symbolPointSize, weight: .medium)
            )
            iconView.contentTintColor = tint
        }
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: size),
            heightAnchor.constraint(equalToConstant: size),
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }

    private func refresh() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            layer?.backgroundColor = tintColor.withAlphaComponent(isDark ? 0.16 : 0.11).cgColor
            iconView.contentTintColor = tintColor
        }
    }
}
