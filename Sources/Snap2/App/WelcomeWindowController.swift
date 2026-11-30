import AppKit

/// 首启欢迎窗口 — 原生 macOS 引导风格：无冗余卡片底块，以清晰图标徽章与层级留白聚焦核心体验。
final class WelcomeWindowController: NSWindowController {

    private var onComplete: (() -> Void)?

    /// 主按钮 / 提示 label 引用，授权流程里用来切换文案
    private weak var startButton: NSButton?
    private weak var permLabel: NSTextField?

    init(onComplete: @escaping () -> Void) {
        self.onComplete = onComplete

        let size = NSSize(width: 560, height: 500)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "欢迎使用 \(AppInfo.name)"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.center()
        window.backgroundColor = .windowBackgroundColor
        // 跟随系统明暗
        window.appearance = nil

        super.init(window: window)
        setupContent()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private func setupContent() {
        guard let contentView = window?.contentView else { return }

        let column = NSStackView()
        column.orientation = .vertical
        column.alignment = .centerX
        column.spacing = 12
        column.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(column)

        // 顶部品牌：Logo + 标题 + 单行清晰定位
        let logo = NSImageView()
        logo.image = AppInfo.appIcon
        logo.imageScaling = .scaleProportionallyUpOrDown
        logo.translatesAutoresizingMaskIntoConstraints = false
        logo.widthAnchor.constraint(equalToConstant: 72).isActive = true
        logo.heightAnchor.constraint(equalToConstant: 72).isActive = true
        column.addArrangedSubview(logo)
        column.setCustomSpacing(14, after: logo)

        let title = NSTextField(labelWithString: "欢迎使用 \(AppInfo.name)")
        title.font = NSFont.systemFont(ofSize: 24, weight: .bold)
        title.textColor = .labelColor
        title.backgroundColor = .clear
        title.alignment = .center
        column.addArrangedSubview(title)
        column.setCustomSpacing(6, after: title)

        let subtitle = NSTextField(labelWithString: "轻盈快捷的 macOS 截图、即时标注与区域录屏工具")
        subtitle.font = NSFont.systemFont(ofSize: 13)
        subtitle.textColor = .secondaryLabelColor
        subtitle.backgroundColor = .clear
        subtitle.alignment = .center
        column.addArrangedSubview(subtitle)
        column.setCustomSpacing(26, after: subtitle)

        // 核心能力：2×2 无框原生网格（彩色柔和图标徽章 + 清晰双行文字）
        let features: [(String, NSColor, String, String)] = [
            ("crop", .controlAccentColor, "区域截图", "框选即进标注，悬停内容完整保留"),
            ("scribble.variable", .systemIndigo, "即时标注", "箭头、形状、画笔、文字与马赛克"),
            ("record.circle", .systemRed, "区域录屏", "精准录制框选区域，导出高清 MP4"),
            ("keyboard", .systemOrange, "全键盘流", "1–7 切工具，↩ 复制，⌘W 关窗"),
        ]

        let grid = NSGridView()
        grid.columnSpacing = 24
        grid.rowSpacing = 18
        grid.translatesAutoresizingMaskIntoConstraints = false
        grid.addRow(with: [
            makeFeatureItem(symbol: features[0].0, tint: features[0].1, title: features[0].2, desc: features[0].3),
            makeFeatureItem(symbol: features[1].0, tint: features[1].1, title: features[1].2, desc: features[1].3),
        ])
        grid.addRow(with: [
            makeFeatureItem(symbol: features[2].0, tint: features[2].1, title: features[2].2, desc: features[2].3),
            makeFeatureItem(symbol: features[3].0, tint: features[3].1, title: features[3].2, desc: features[3].3),
        ])
        column.addArrangedSubview(grid)
        column.setCustomSpacing(26, after: grid)

        // 权限提示卡片（使用统一的 GroupedCardView，浅/深色下干净克制）
        let permBox = GroupedCardView()
        permBox.translatesAutoresizingMaskIntoConstraints = false
        column.addArrangedSubview(permBox)
        column.setCustomSpacing(20, after: permBox)

        let permIcon = TintedIconBadge(symbol: "lock.shield",
                                       tint: .controlAccentColor,
                                       size: 32,
                                       symbolPointSize: 15,
                                       cornerRadius: 8)
        permBox.addSubview(permIcon)

        let permTitle = NSTextField(labelWithString: "需要「屏幕录制」权限")
        permTitle.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        permTitle.textColor = .labelColor
        permTitle.backgroundColor = .clear
        permTitle.translatesAutoresizingMaskIntoConstraints = false
        permBox.addSubview(permTitle)

        let permLabel = NSTextField(labelWithString: "点击下方按钮将打开系统设置引导授权，完成后自动进入。")
        permLabel.font = NSFont.systemFont(ofSize: 11.5)
        permLabel.textColor = .secondaryLabelColor
        permLabel.backgroundColor = .clear
        permLabel.maximumNumberOfLines = 2
        permLabel.lineBreakMode = .byWordWrapping
        permLabel.translatesAutoresizingMaskIntoConstraints = false
        permBox.addSubview(permLabel)
        self.permLabel = permLabel

        NSLayoutConstraint.activate([
            permBox.widthAnchor.constraint(equalToConstant: 472),

            permIcon.leadingAnchor.constraint(equalTo: permBox.leadingAnchor, constant: 14),
            permIcon.centerYAnchor.constraint(equalTo: permBox.centerYAnchor),

            permTitle.leadingAnchor.constraint(equalTo: permIcon.trailingAnchor, constant: 12),
            permTitle.topAnchor.constraint(equalTo: permBox.topAnchor, constant: 12),
            permTitle.trailingAnchor.constraint(lessThanOrEqualTo: permBox.trailingAnchor, constant: -14),

            permLabel.leadingAnchor.constraint(equalTo: permTitle.leadingAnchor),
            permLabel.topAnchor.constraint(equalTo: permTitle.bottomAnchor, constant: 3),
            permLabel.trailingAnchor.constraint(lessThanOrEqualTo: permBox.trailingAnchor, constant: -14),
            permLabel.bottomAnchor.constraint(equalTo: permBox.bottomAnchor, constant: -12),
        ])

        // 主按钮：原生 .large Aqua 按钮，高度由系统控件自然渲染，不强行拉伸变形
        let btn = NSButton(title: "授权并开始使用", target: self, action: #selector(startTapped))
        btn.bezelStyle = .rounded
        btn.controlSize = .large
        btn.keyEquivalent = "\r"
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.widthAnchor.constraint(greaterThanOrEqualToConstant: 210).isActive = true
        column.addArrangedSubview(btn)
        self.startButton = btn
        column.setCustomSpacing(8, after: btn)

        let footnote = NSTextField(labelWithString: "授权完成后将自动继续，无需重启应用")
        footnote.font = NSFont.systemFont(ofSize: 11)
        footnote.textColor = .tertiaryLabelColor
        footnote.alignment = .center
        footnote.backgroundColor = .clear
        column.addArrangedSubview(footnote)

        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 40),
            column.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            column.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -20),
            column.leadingAnchor.constraint(greaterThanOrEqualTo: contentView.leadingAnchor, constant: 28),
            column.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -28),
        ])
    }

    private func makeFeatureItem(symbol: String, tint: NSColor, title: String, desc: String) -> NSView {
        let item = NSView()
        item.translatesAutoresizingMaskIntoConstraints = false

        let badge = TintedIconBadge(symbol: symbol, tint: tint, size: 34, symbolPointSize: 16, cornerRadius: 9)
        item.addSubview(badge)

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = .labelColor
        titleLabel.backgroundColor = .clear
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        item.addSubview(titleLabel)

        let descLabel = NSTextField(labelWithString: desc)
        descLabel.font = NSFont.systemFont(ofSize: 11.5)
        descLabel.textColor = .secondaryLabelColor
        descLabel.backgroundColor = .clear
        descLabel.maximumNumberOfLines = 2
        descLabel.lineBreakMode = .byWordWrapping
        descLabel.translatesAutoresizingMaskIntoConstraints = false
        item.addSubview(descLabel)

        NSLayoutConstraint.activate([
            item.widthAnchor.constraint(equalToConstant: 224),

            badge.leadingAnchor.constraint(equalTo: item.leadingAnchor),
            badge.topAnchor.constraint(equalTo: item.topAnchor, constant: 2),

            titleLabel.leadingAnchor.constraint(equalTo: badge.trailingAnchor, constant: 12),
            titleLabel.topAnchor.constraint(equalTo: item.topAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: item.trailingAnchor),

            descLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            descLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            descLabel.trailingAnchor.constraint(equalTo: item.trailingAnchor),
            descLabel.bottomAnchor.constraint(lessThanOrEqualTo: item.bottomAnchor),
            item.bottomAnchor.constraint(greaterThanOrEqualTo: badge.bottomAnchor, constant: 2),
        ])

        return item
    }

    // MARK: - 键盘兜底（常规 ⌘W 已由主菜单接管）

    override func keyDown(with event: NSEvent) {
        let mods = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .numericPad, .function])
        if mods == .command, event.charactersIgnoringModifiers?.lowercased() == "w" {
            window?.performClose(nil)
            return
        }
        super.keyDown(with: event)
    }

    // MARK: - 授权流程

    @objc private func startTapped() {
        // 已有权限：直接走完成流程
        if CGPreflightScreenCaptureAccess() {
            finishOnboarding()
            return
        }
        beginAwaitingPermission()

        var sourceFrame: CGRect? = nil
        if let button = startButton, let window = button.window {
            let rectInWindow = button.convert(button.bounds, to: nil)
            sourceFrame = window.convertToScreen(rectInWindow)
        }
        PermissionAssistant.shared.present(
            panel: .screenRecording,
            from: sourceFrame,
            onGranted: { [weak self] in self?.finishOnboarding() },
            onCancel: { [weak self] in self?.resetForPermissionRetry() }
        )
    }

    private func beginAwaitingPermission() {
        startButton?.title = "等待授权…"
        startButton?.isEnabled = false
        permLabel?.stringValue = "请把图标拖进系统设置的列表，授权完成后将自动继续。"
    }

    private func resetForPermissionRetry() {
        startButton?.isEnabled = true
        startButton?.title = "再次尝试授权"
        permLabel?.stringValue = "未检测到授权。请点击下方按钮重新打开授权引导。"
    }

    private func finishOnboarding() {
        UserDefaults.standard.set(true, forKey: UDKey.hasCompletedOnboarding)
        window?.close()
        SettingsWindowController.shared.showWindow()
        onComplete?()
        onComplete = nil
    }

    func showWindow() {
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
