import AppKit

/// 设置窗口 — 原生 macOS System Settings 风格：左侧毛玻璃侧边栏 + 右侧分组详情区。
final class SettingsWindowController: NSWindowController {

    static let shared = SettingsWindowController()

    // 详情视图缓存
    private let generalVC = SettingsViewController(settingsType: .general)
    private let hotkeyVC  = SettingsViewController(settingsType: .hotkey)
    private let aboutVC   = SettingsViewController(settingsType: .about)

    // 侧边栏与详情容器
    private var sidebarStack: NSStackView!
    private var sidebarItems: [SidebarItemView] = []
    private var detailColumn: NSView!
    /// 当前挂载在 detailColumn 里的滚动视图（切换时整体移除重建）
    private var detailScrollView: NSScrollView?
    /// documentView ↔ clipView 的适配约束；换页前显式 deactivate，防止换回旧页时残留死约束
    private var detailFitConstraints: [NSLayoutConstraint] = []

    // 侧边栏底部 — 可点击版本号 + 升级胶囊
    private var versionButton: VersionLinkButton!
    private var upgradePill: UpgradePillButton!

    private enum Tab: Int, CaseIterable {
        case general, hotkey, about

        var label: String {
            switch self {
            case .general: return "通用"
            case .hotkey:  return "快捷键"
            case .about:   return "关于"
            }
        }
        var icon: String {
            switch self {
            case .general: return "gearshape"
            case .hotkey:  return "keyboard"
            case .about:   return "info.circle"
            }
        }
        var selectedIcon: String {
            switch self {
            case .general: return "gearshape.fill"
            case .hotkey:  return "keyboard.fill"
            case .about:   return "info.circle.fill"
            }
        }
    }

    private var currentTab: Tab = .general
    private var hasSelectedInitialTab = false

    private init() {
        let size = NSSize(width: 760, height: 600)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Snap² 设置"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.backgroundColor = .windowBackgroundColor
        window.minSize = NSSize(width: 680, height: 460)
        window.center()
        // 跟随系统明暗
        window.appearance = nil

        super.init(window: window)
        buildLayout()
        setupUpdateObservers()
        applyInitialUpdateState()
        select(tab: .general, animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - 布局

    private func buildLayout() {
        guard let contentView = window?.contentView else { return }

        // —— 侧边栏（系统 sidebar 材质）——
        let sidebarWidth = Layout.sidebarWidth
        let sidebar = NSVisualEffectView()
        sidebar.material = .sidebar
        sidebar.blendingMode = .behindWindow
        sidebar.state = .active
        sidebar.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(sidebar)

        // 侧边栏右侧 1px 分隔线
        let divider = AppearanceAwareDivider()
        divider.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(divider)

        // 侧边栏品牌：App 图标 + 名称
        let brand = NSStackView()
        brand.orientation = .horizontal
        brand.spacing = 9
        brand.alignment = .centerY
        brand.translatesAutoresizingMaskIntoConstraints = false

        let brandIcon = NSImageView()
        brandIcon.image = AppInfo.appIcon
        brandIcon.imageScaling = .scaleProportionallyUpOrDown
        brandIcon.translatesAutoresizingMaskIntoConstraints = false
        brand.addArrangedSubview(brandIcon)

        let brandTitle = NSTextField(labelWithString: AppInfo.name)
        brandTitle.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        brandTitle.textColor = .labelColor
        brandTitle.backgroundColor = .clear
        brand.addArrangedSubview(brandTitle)

        sidebar.addSubview(brand)

        NSLayoutConstraint.activate([
            brandIcon.widthAnchor.constraint(equalToConstant: 26),
            brandIcon.heightAnchor.constraint(equalToConstant: 26),
        ])

        // 导航列表
        sidebarStack = NSStackView()
        sidebarStack.orientation = .vertical
        sidebarStack.spacing = 3
        sidebarStack.alignment = .leading
        sidebarStack.translatesAutoresizingMaskIntoConstraints = false
        sidebar.addSubview(sidebarStack)

        for tab in Tab.allCases {
            let item = SidebarItemView(icon: tab.icon, selectedIcon: tab.selectedIcon, title: tab.label)
            item.onClick = { [weak self] in self?.select(tab: tab, animated: true) }
            item.translatesAutoresizingMaskIntoConstraints = false
            item.heightAnchor.constraint(equalToConstant: 32).isActive = true
            item.widthAnchor.constraint(equalToConstant: sidebarWidth - 20).isActive = true
            sidebarStack.addArrangedSubview(item)
            sidebarItems.append(item)
        }

        // 底部：可点击版本号 + 升级胶囊（默认隐藏）
        versionButton = VersionLinkButton(text: "v\(AppInfo.version)")
        versionButton.onClick = { [weak self] in self?.triggerUpdateCheck() }

        upgradePill = UpgradePillButton()
        upgradePill.isHidden = true
        upgradePill.onClick = { [weak self] in self?.triggerUpdateCheck() }

        let footer = NSStackView(views: [versionButton, upgradePill])
        footer.orientation = .horizontal
        footer.spacing = 6
        footer.alignment = .centerY
        footer.translatesAutoresizingMaskIntoConstraints = false
        sidebar.addSubview(footer)

        // —— 详情列 ——
        // 用 999 优先级右缘等式 + 1000 级上限保证内容列在窗口拉宽时保持阅读宽度，
        // 又不会与 NSScrollView 拥抱优先级平局导致塌缩。
        let maxColumnWidth: CGFloat = 600
        detailColumn = NSView()
        detailColumn.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(detailColumn)

        let stretchToEdge = detailColumn.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
        stretchToEdge.priority = NSLayoutConstraint.Priority(999)
        NSLayoutConstraint.activate([
            detailColumn.leadingAnchor.constraint(equalTo: divider.trailingAnchor),
            detailColumn.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor),
            detailColumn.widthAnchor.constraint(lessThanOrEqualToConstant: maxColumnWidth),
            detailColumn.widthAnchor.constraint(greaterThanOrEqualToConstant: 380),
            stretchToEdge,
            detailColumn.topAnchor.constraint(equalTo: contentView.topAnchor),
            detailColumn.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])

        // —— 约束 ——
        NSLayoutConstraint.activate([
            sidebar.topAnchor.constraint(equalTo: contentView.topAnchor),
            sidebar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            sidebar.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            sidebar.widthAnchor.constraint(equalToConstant: sidebarWidth),

            divider.topAnchor.constraint(equalTo: contentView.topAnchor),
            divider.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            divider.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            divider.widthAnchor.constraint(equalToConstant: 1),

            // 避开交通灯区域，与右侧大标题基线和谐对齐
            brand.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: 42),
            brand.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 16),

            sidebarStack.topAnchor.constraint(equalTo: brand.bottomAnchor, constant: 16),
            sidebarStack.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 10),
            sidebarStack.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -10),

            footer.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor, constant: -14),
            footer.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 14),
            footer.trailingAnchor.constraint(lessThanOrEqualTo: sidebar.trailingAnchor, constant: -10),
        ])
    }

    // MARK: - 切换

    private func select(tab: Tab, animated: Bool = true) {
        if hasSelectedInitialTab && tab == currentTab && detailScrollView != nil {
            return
        }
        hasSelectedInitialTab = true
        currentTab = tab
        for (i, item) in sidebarItems.enumerated() {
            item.setSelected(i == tab.rawValue)
        }

        let vc: NSViewController
        switch tab {
        case .general: vc = generalVC
        case .hotkey:  vc = hotkeyVC
        case .about:   vc = aboutVC
        }

        // 换页 = 整体摘掉旧滚动视图，并 deactivate 旧适配约束，避免 NSClipView 异常或死约束残留。
        NSLayoutConstraint.deactivate(detailFitConstraints)
        detailFitConstraints = []
        detailScrollView?.removeFromSuperview()

        let v = vc.view
        v.translatesAutoresizingMaskIntoConstraints = false

        let scroll = NSScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.verticalScrollElasticity = .allowed
        detailColumn.addSubview(scroll)
        scroll.documentView = v
        detailScrollView = scroll

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: detailColumn.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: detailColumn.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: detailColumn.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: detailColumn.bottomAnchor),
        ])

        // documentView 使用 FlippedView（顶部向下），宽度撑满可视区，高度随内容自然生长
        let fit = [
            v.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            v.trailingAnchor.constraint(equalTo: scroll.contentView.trailingAnchor),
            v.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
        ]
        NSLayoutConstraint.activate(fit)
        detailFitConstraints = fit

        // 复位滚动位置到顶部
        scroll.contentView.scroll(to: .zero)
        scroll.reflectScrolledClipView(scroll.contentView)

        if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            scroll.alphaValue = 0.0
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                scroll.animator().alphaValue = 1.0
            }
        }
    }

    // MARK: - 键盘导航

    /// ↑/↓ 在分页间循环切换，⌘1…⌘3 直达，⌘W 兜底关闭窗口（常规路径由主菜单 ⌘W 接管）。
    override func keyDown(with event: NSEvent) {
        guard event.window === window else {
            super.keyDown(with: event)
            return
        }
        let mods = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .numericPad, .function])
        let tabs = Tab.allCases

        if mods == .command {
            if event.charactersIgnoringModifiers?.lowercased() == "w" {
                window?.performClose(nil)
                return
            }
            if let digit = event.charactersIgnoringModifiers.flatMap({ Int($0) }),
               (1...tabs.count).contains(digit) {
                select(tab: tabs[digit - 1], animated: true)
                return
            }
        }
        switch event.keyCode {
        case 125: // ↓
            select(tab: tabs[(currentTab.rawValue + 1) % tabs.count], animated: true)
        case 126: // ↑
            select(tab: tabs[(currentTab.rawValue - 1 + tabs.count) % tabs.count], animated: true)
        default:
            super.keyDown(with: event)
        }
    }

    // MARK: - 更新检查 UI 联动

    private func setupUpdateObservers() {
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(handleUpdateAvailable(_:)),
                       name: .updateAvailable, object: nil)
        nc.addObserver(self, selector: #selector(handleUpdateNotAvailable(_:)),
                       name: .updateNotAvailable, object: nil)
    }

    private func applyInitialUpdateState() {
        if let latest = UpdateAvailabilityStore.cachedLatestVersionIfNewer {
            upgradePill.setLatestVersion(latest)
            upgradePill.isHidden = false
        } else {
            upgradePill.isHidden = true
        }
    }

    @objc private func handleUpdateAvailable(_ note: Notification) {
        guard let outcome = note.object as? UpdateChecker.Outcome,
              case .newer(_, let latest, _, _) = outcome else { return }
        upgradePill.setLatestVersion(latest)
        upgradePill.isHidden = false
    }

    @objc private func handleUpdateNotAvailable(_ note: Notification) {
        upgradePill.isHidden = true
    }

    private func triggerUpdateCheck() {
        // 把 alert / 安装流程委托给菜单栏控制器统一处理
        NotificationCenter.default.post(name: .updateCheckRequested, object: nil)
    }

    // MARK: - 显示

    func showWindow() {
        guard let window = self.window else { return }
        if !window.isVisible { window.center() }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// 菜单栏「关于」入口统一跳设置窗的关于页（替代系统 about 面板，避免两套信息）。
    func showAboutPage() {
        select(tab: .about, animated: false)
        showWindow()
    }
}

// MARK: - 侧边栏单项

final class SidebarItemView: NSView {

    var onClick: (() -> Void)?

    private let iconName: String
    private let selectedIconName: String
    private let bgLayer = CALayer()
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")

    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    private var isSelected = false
    private var keyObservers: [NSObjectProtocol] = []

    init(icon: String, selectedIcon: String, title: String) {
        self.iconName = icon
        self.selectedIconName = selectedIcon
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true

        bgLayer.cornerRadius = 7
        bgLayer.cornerCurve = .continuous
        layer?.addSublayer(bgLayer)

        iconView.imageAlignment = .alignCenter
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        titleLabel.stringValue = title
        titleLabel.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        titleLabel.textColor = .labelColor
        titleLabel.backgroundColor = .clear
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 18),
            iconView.heightAnchor.constraint(equalToConstant: 18),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 8),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -10),
        ])

        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        rebuildHoverTrackingArea(existing: &trackingArea)
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true; refresh() }
    override func mouseExited(with event: NSEvent)  { isHovered = false; refresh() }
    override func mouseDown(with event: NSEvent)    { onClick?() }

    /// 挂进窗口后监听 key 状态：失焦时选中态降为系统 unemphasized 色（macOS 标准行为）
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        keyObservers.forEach(NotificationCenter.default.removeObserver)
        keyObservers = []
        guard let window = window else { return }
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            keyObservers.append(NotificationCenter.default.addObserver(
                forName: name, object: window, queue: .main
            ) { [weak self] _ in self?.refresh() })
        }
        refresh()
    }

    deinit {
        keyObservers.forEach(NotificationCenter.default.removeObserver)
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bgLayer.frame = bounds
        CATransaction.commit()
    }

    func setSelected(_ selected: Bool) {
        isSelected = selected
        refresh()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }

    private func refresh() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let symName = isSelected ? selectedIconName : iconName
            let weight: NSFont.Weight = isSelected ? .medium : .regular
            if let img = NSImage(systemSymbolName: symName, accessibilityDescription: titleLabel.stringValue) {
                iconView.image = img.withSymbolConfiguration(
                    NSImage.SymbolConfiguration(pointSize: 13.5, weight: weight)
                )
            }

            CATransaction.begin()
            CATransaction.setAnimationDuration(Glass.animDuration)

            if isSelected {
                let emphasized = window?.isKeyWindow ?? true
                bgLayer.backgroundColor = (emphasized
                    ? NSColor.selectedContentBackgroundColor
                    : NSColor.unemphasizedSelectedContentBackgroundColor).cgColor
                titleLabel.textColor = emphasized ? .white : .labelColor
                iconView.contentTintColor = emphasized ? .white : .labelColor
            } else if isHovered {
                bgLayer.backgroundColor = NSColor.labelColor.withAlphaComponent(0.07).cgColor
                titleLabel.textColor = .labelColor
                iconView.contentTintColor = .labelColor
            } else {
                bgLayer.backgroundColor = NSColor.clear.cgColor
                titleLabel.textColor = .labelColor
                iconView.contentTintColor = .secondaryLabelColor
            }
            CATransaction.commit()
        }
    }
}

// MARK: - 侧边栏底部 — 版本号 / 升级胶囊

/// 版本号样式的可点击 "链接"，hover 时变亮，点击触发 onClick。
final class VersionLinkButton: NSView {

    var onClick: (() -> Void)?

    private let label = NSTextField(labelWithString: "")
    private var trackingArea: NSTrackingArea?
    private var isHovered = false

    init(text: String) {
        super.init(frame: .zero)
        wantsLayer = true

        label.stringValue = text
        label.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        label.backgroundColor = .clear
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
        ])

        toolTip = "点击检查更新"
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func setText(_ s: String) { label.stringValue = s }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        rebuildHoverTrackingArea(existing: &trackingArea,
                                 options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect, .cursorUpdate])
    }

    override func cursorUpdate(with event: NSEvent) { NSCursor.pointingHand.set() }
    override func mouseEntered(with event: NSEvent) { isHovered = true; refresh() }
    override func mouseExited(with event: NSEvent)  { isHovered = false; refresh() }
    override func mouseDown(with event: NSEvent)    { onClick?() }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }

    private func refresh() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            label.textColor = isHovered ? .labelColor : .tertiaryLabelColor
        }
    }
}

/// 升级胶囊按钮：系统强调色平铺 + 向上箭头 + "升级" 文字。
/// 仅在有新版本时由外部 setLatestVersion + 取消 isHidden 显示。
final class UpgradePillButton: NSView {

    var onClick: (() -> Void)?

    private let bgLayer = CALayer()
    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "升级")
    private var trackingArea: NSTrackingArea?
    private var isHovered = false

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 60, height: 18))
        wantsLayer = true
        layer?.masksToBounds = false

        bgLayer.cornerRadius = 9
        bgLayer.cornerCurve = .continuous
        layer?.addSublayer(bgLayer)

        let cfg = NSImage.SymbolConfiguration(pointSize: 9, weight: .bold)
        iconView.image = NSImage(systemSymbolName: "arrow.up.circle.fill",
                                 accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg)
        iconView.contentTintColor = .white
        iconView.translatesAutoresizingMaskIntoConstraints = false

        label.font = NSFont.systemFont(ofSize: 10, weight: .semibold)
        label.textColor = .white
        label.backgroundColor = .clear
        label.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView(views: [iconView, label])
        stack.orientation = .horizontal
        stack.spacing = 3
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            heightAnchor.constraint(equalToConstant: 18),
        ])

        toolTip = "发现新版本，点击立即升级"
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func setLatestVersion(_ v: String) {
        label.stringValue = "升级 v\(v)"
        label.sizeToFit()
        invalidateIntrinsicContentSize()
        needsLayout = true
        toolTip = "新版本 v\(v) 可用，点击升级"
    }

    override var intrinsicContentSize: NSSize {
        let textWidth = label.intrinsicContentSize.width
        return NSSize(width: max(60, textWidth + 36), height: 18)
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bgLayer.frame = bounds
        CATransaction.commit()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        rebuildHoverTrackingArea(existing: &trackingArea,
                                 options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect, .cursorUpdate])
    }

    override func cursorUpdate(with event: NSEvent) { NSCursor.pointingHand.set() }
    override func mouseEntered(with event: NSEvent) { isHovered = true; refresh() }
    override func mouseExited(with event: NSEvent)  { isHovered = false; refresh() }
    override func mouseDown(with event: NSEvent)    { onClick?() }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }

    private func refresh() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            bgLayer.backgroundColor = NSColor.controlAccentColor
                .withAlphaComponent(isHovered ? 0.85 : 1.0).cgColor
        }
    }
}
