import AppKit
import Carbon.HIToolbox
import CoreGraphics

enum SettingsType {
    case general
    case hotkey
    case about
}

// MARK: - 设置详情视图

final class SettingsViewController: NSViewController {

    /// 当前进程架构的可读描述（编译期决定，universal 二进制下随实际加载架构呈现）
    static let runtimeArchDescription: String = {
        #if arch(arm64)
        return "Apple Silicon · arm64"
        #elseif arch(x86_64)
        return "Intel · x86_64"
        #else
        return "未知架构"
        #endif
    }()

    private let settingsType: SettingsType

    // 通用设置控件
    private var launchAtLoginSwitch: NSSwitch?
    private var savePathControl: NSPathControl?
    private var formatPopup: NSPopUpButton?
    private var qualitySlider: NSSlider?
    private var qualityValueLabel: NSTextField?
    private var qualityRow: NSView?
    private var hoverStatusBadge: StatusPillBadge?
    private var hoverEnhanceButton: NSButton?

    // 快捷键设置控件（按 Action 索引，方便重置时刷新对应行）
    private var hotkeyRecorderViews: [HotkeyManager.Action: HotkeyRecorderView] = [:]

    init(settingsType: SettingsType) {
        self.settingsType = settingsType
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        // 使用 FlippedView 确保在 NSScrollView 内从顶部开始自然排布
        let container = FlippedView(frame: NSRect(x: 0, y: 0, width: 520, height: 500))
        container.wantsLayer = true
        self.view = container

        // 页面大标题 + 副标题
        let (header, subtitle) = headerStrings()
        let titleLabel = NSTextField(labelWithString: header)
        titleLabel.font = Layout.titleFont
        titleLabel.textColor = .labelColor
        titleLabel.backgroundColor = .clear
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(titleLabel)

        let subtitleLabel = NSTextField(labelWithString: subtitle)
        subtitleLabel.font = Layout.subtitleFont
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.backgroundColor = .clear
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(subtitleLabel)

        // 内容容器
        let content = FlippedView()
        content.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(content)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: container.topAnchor, constant: 34),
            titleLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Layout.contentInset),
            titleLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -Layout.contentInset),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),

            content.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 20),
            content.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Layout.contentInset),
            content.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -Layout.contentInset),
            content.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -Layout.contentInset),
        ])

        switch settingsType {
        case .general: setupGeneralSettings(in: content)
        case .hotkey:  setupHotkeySettings(in: content)
        case .about:   setupAboutSection(in: content)
        }
    }

    private func headerStrings() -> (String, String) {
        switch settingsType {
        case .general: return ("通用", "管理启动方式、导出格式与默认行为")
        case .hotkey:  return ("快捷键", "自定义区域截图与区域录屏的全局快捷键")
        case .about:   return ("关于 \(AppInfo.name)", "应用版本与运行环境信息")
        }
    }

    // MARK: - 内嵌分组卡片（对标 macOS System Settings）

    /// 创建「分区标题 + GroupedCardView」结构，把传入行按顺序装进卡片并自动插入内缩分隔线。
    private func makeGroupedSection(title: String?, rows: [NSView]) -> NSView {
        let wrapper = NSStackView()
        wrapper.orientation = .vertical
        wrapper.spacing = Layout.sectionTitleGap
        wrapper.alignment = .leading
        wrapper.translatesAutoresizingMaskIntoConstraints = false

        if let title = title {
            let titleLabel = NSTextField(labelWithString: title)
            titleLabel.font = Layout.sectionFont
            titleLabel.textColor = .secondaryLabelColor
            titleLabel.backgroundColor = .clear
            titleLabel.translatesAutoresizingMaskIntoConstraints = false

            // 分区标题轻微右移 4pt，与卡片内部内容视觉对齐
            let headerContainer = NSView()
            headerContainer.translatesAutoresizingMaskIntoConstraints = false
            headerContainer.addSubview(titleLabel)
            NSLayoutConstraint.activate([
                titleLabel.leadingAnchor.constraint(equalTo: headerContainer.leadingAnchor, constant: 4),
                titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: headerContainer.trailingAnchor),
                titleLabel.topAnchor.constraint(equalTo: headerContainer.topAnchor),
                titleLabel.bottomAnchor.constraint(equalTo: headerContainer.bottomAnchor),
            ])
            wrapper.addArrangedSubview(headerContainer)
            headerContainer.widthAnchor.constraint(equalTo: wrapper.widthAnchor).isActive = true
        }

        let card = GroupedCardView()
        card.translatesAutoresizingMaskIntoConstraints = false

        let rowsStack = NSStackView()
        rowsStack.orientation = .vertical
        rowsStack.spacing = 0
        rowsStack.alignment = .leading
        rowsStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(rowsStack)

        NSLayoutConstraint.activate([
            rowsStack.topAnchor.constraint(equalTo: card.topAnchor),
            rowsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            rowsStack.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            rowsStack.trailingAnchor.constraint(equalTo: card.trailingAnchor),
        ])

        for (i, row) in rows.enumerated() {
            if i < rows.count - 1 {
                attachInsetSeparator(to: row)
            }
            rowsStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true
        }

        wrapper.addArrangedSubview(card)
        card.widthAnchor.constraint(equalTo: wrapper.widthAnchor).isActive = true
        return wrapper
    }

    private func makeRow(label: String,
                         subtitle: String? = nil,
                         leadingIcon: NSView? = nil,
                         control: NSView) -> NSView
    {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = NSTextField(labelWithString: label)
        titleLabel.font = Layout.rowFont
        titleLabel.textColor = .labelColor
        titleLabel.backgroundColor = .clear
        titleLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        let textStack = NSStackView()
        textStack.orientation = .vertical
        textStack.spacing = 2
        textStack.alignment = .leading
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.addArrangedSubview(titleLabel)

        if let subtitle = subtitle {
            let subLabel = NSTextField(labelWithString: subtitle)
            subLabel.font = Layout.rowDetailFont
            subLabel.textColor = .secondaryLabelColor
            subLabel.backgroundColor = .clear
            subLabel.lineBreakMode = .byTruncatingTail
            textStack.addArrangedSubview(subLabel)
        }

        row.addSubview(textStack)

        control.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(control)

        var constraints: [NSLayoutConstraint] = [
            textStack.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: control.leadingAnchor, constant: -14),

            control.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -Layout.cardPaddingX),
            control.centerYAnchor.constraint(equalTo: row.centerYAnchor),
        ]

        if let icon = leadingIcon {
            icon.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(icon)
            constraints.append(contentsOf: [
                icon.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: Layout.cardPaddingX),
                icon.centerYAnchor.constraint(equalTo: row.centerYAnchor),
                textStack.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 11),
            ])
        } else {
            constraints.append(
                textStack.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: Layout.cardPaddingX)
            )
        }

        let height: CGFloat = subtitle != nil ? Layout.subtitleRowHeight : Layout.rowHeight
        constraints.append(row.heightAnchor.constraint(equalToConstant: height))
        NSLayoutConstraint.activate(constraints)
        return row
    }

    private func attachInsetSeparator(to row: NSView) {
        let sep = AppearanceAwareDivider(alpha: 0.7)
        sep.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(sep)
        NSLayoutConstraint.activate([
            sep.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: Layout.cardPaddingX),
            sep.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -Layout.cardPaddingX),
            sep.bottomAnchor.constraint(equalTo: row.bottomAnchor),
            sep.heightAnchor.constraint(equalToConstant: 1),
        ])
    }

    // MARK: - 通用设置

    private func setupGeneralSettings(in parent: NSView) {
        let defaults = UserDefaults.standard

        // —— 分区 1: 启动 ——
        let toggle = NSSwitch()
        toggle.controlSize = .small
        toggle.state = LaunchAtLogin.isEnabled ? .on : .off
        toggle.isEnabled = LaunchAtLogin.isSupported
        if !LaunchAtLogin.isSupported {
            toggle.toolTip = "应用内开关需要 macOS 13；可在系统偏好设置 → 用户与群组 → 登录项中手动添加 Snap²"
        }
        toggle.target = self
        toggle.action = #selector(launchAtLoginChanged(_:))
        launchAtLoginSwitch = toggle
        let rowLaunch = makeRow(
            label: LaunchAtLogin.isSupported ? "开机自启动" : "开机自启动（macOS 13+）",
            subtitle: LaunchAtLogin.isSupported
                ? "登录 macOS 时自动在菜单栏运行，按 ⌘W 可快速关闭本窗口"
                : "可在系统偏好设置 → 用户与群组 → 登录项中手动添加",
            control: toggle
        )
        let section1 = makeGroupedSection(title: "启动", rows: [rowLaunch])

        // —— 分区 2: 截图与导出 ——
        let currentPath = defaults.string(forKey: UDKey.saveDirectory)
            ?? NSSearchPathForDirectoriesInDomains(.desktopDirectory, .userDomainMask, true).first
            ?? "~/Desktop"

        let pathControl = NSPathControl()
        pathControl.controlSize = .small
        pathControl.pathStyle = .standard
        pathControl.url = URL(fileURLWithPath: currentPath)
        pathControl.toolTip = currentPath
        savePathControl = pathControl

        let chooseBtn = NSButton(title: "更改…", target: self, action: #selector(chooseSaveDirectory(_:)))
        chooseBtn.bezelStyle = .rounded
        chooseBtn.controlSize = .small

        let pathStack = NSStackView(views: [pathControl, chooseBtn])
        pathStack.orientation = .horizontal
        pathStack.spacing = 8
        pathStack.alignment = .centerY
        pathControl.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        pathControl.widthAnchor.constraint(lessThanOrEqualToConstant: 260).isActive = true

        let rowPath = makeRow(label: "保存位置", control: pathStack)

        // 图片格式
        let popup = NSPopUpButton(frame: .zero, pullsDown: false)
        popup.addItems(withTitles: ["PNG（无损）", "JPEG（压缩）"])
        let savedFormat = defaults.string(forKey: UDKey.imageFormat) ?? "png"
        popup.selectItem(at: savedFormat == "jpeg" ? 1 : 0)
        popup.target = self
        popup.action = #selector(formatChanged(_:))
        popup.controlSize = .regular
        popup.widthAnchor.constraint(greaterThanOrEqualToConstant: 148).isActive = true
        formatPopup = popup
        let rowFormat = makeRow(label: "图片格式", control: popup)

        // JPEG 质量
        let savedQuality = defaults.object(forKey: UDKey.jpegQuality) != nil
            ? defaults.double(forKey: UDKey.jpegQuality) : 0.85

        let slider = NSSlider(value: savedQuality, minValue: 0.1, maxValue: 1.0,
                              target: self, action: #selector(qualitySliderChanged(_:)))
        slider.controlSize = .small
        slider.widthAnchor.constraint(equalToConstant: 132).isActive = true
        qualitySlider = slider

        let valLabel = NSTextField(labelWithString: "\(Int(savedQuality * 100))%")
        valLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        valLabel.textColor = .secondaryLabelColor
        valLabel.backgroundColor = .clear
        valLabel.alignment = .right
        valLabel.widthAnchor.constraint(equalToConstant: 38).isActive = true
        qualityValueLabel = valLabel

        let qualityStack = NSStackView(views: [slider, valLabel])
        qualityStack.orientation = .horizontal
        qualityStack.spacing = 8
        qualityStack.alignment = .centerY

        let rowQuality = makeRow(label: "JPEG 质量", control: qualityStack)
        qualityRow = rowQuality
        rowQuality.isHidden = !(savedFormat == "jpeg")

        // 回车键行为
        let enterPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        enterPopup.addItems(withTitles: ["复制到剪贴板", "保存到指定目录"])
        enterPopup.selectItem(at: EnterAction.current == .save ? 1 : 0)
        enterPopup.target = self
        enterPopup.action = #selector(enterActionChanged(_:))
        enterPopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 148).isActive = true
        let rowEnter = makeRow(
            label: "回车键行为",
            subtitle: "标注完成后按下 Enter 执行的默认操作",
            control: enterPopup
        )

        let section2 = makeGroupedSection(title: "截图与导出", rows: [rowPath, rowFormat, rowQuality, rowEnter])

        // —— 分区 3: 高级 ——
        let betaToggle = NSSwitch()
        betaToggle.controlSize = .small
        betaToggle.state = defaults.bool(forKey: UDKey.betaUpdates) ? .on : .off
        betaToggle.target = self
        betaToggle.action = #selector(betaUpdatesChanged(_:))
        let rowBeta = makeRow(
            label: "订阅 Beta 更新",
            subtitle: "提前接收最新修复与功能预览构建",
            control: betaToggle
        )

        let available = Self.isHoverEnhanceAvailable
        let badge = StatusPillBadge(active: available)
        hoverStatusBadge = badge

        let authorizeBtn = NSButton(title: "去授权…", target: self,
                                    action: #selector(authorizeHoverEnhance(_:)))
        authorizeBtn.bezelStyle = .rounded
        authorizeBtn.controlSize = .small
        authorizeBtn.isHidden = available
        hoverEnhanceButton = authorizeBtn

        let hoverStack = NSStackView(views: [badge, authorizeBtn])
        hoverStack.orientation = .horizontal
        hoverStack.spacing = 8
        hoverStack.alignment = .centerY

        let rowHover = makeRow(
            label: "悬停保持增强",
            subtitle: "按键瞬间预冻结画面，保留悬停提示与展开菜单",
            control: hoverStack
        )

        let section3 = makeGroupedSection(title: "高级", rows: [rowBeta, rowHover])

        // —— 整体纵向排布 ——
        let mainStack = NSStackView(views: [section1, section2, section3])
        mainStack.orientation = .vertical
        mainStack.spacing = Layout.sectionGap
        mainStack.alignment = .leading
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(mainStack)

        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: parent.topAnchor),
            mainStack.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            mainStack.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
            mainStack.bottomAnchor.constraint(equalTo: parent.bottomAnchor),

            section1.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            section2.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            section3.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
        ])
    }

    // MARK: - 快捷键设置

    private func setupHotkeySettings(in parent: NSView) {
        let captureRow = makeHotkeyRow(
            action: .capture,
            symbol: "crop",
            tint: .controlAccentColor,
            title: "区域截图",
            subtitle: "拖拽框选屏幕区域并直接进入即时标注",
            defaultHint: "⌃⇧A"
        )
        let recordRow = makeHotkeyRow(
            action: .record,
            symbol: "record.circle",
            tint: .systemRed,
            title: "区域录屏",
            subtitle: "框选录制区域；录制中再次按下即可停止",
            defaultHint: "⌃⇧R"
        )
        let globalSection = makeGroupedSection(title: "全局快捷键", rows: [captureRow, recordRow])

        // 录制提示
        let hintIcon = NSImageView()
        hintIcon.image = NSImage(systemSymbolName: "info.circle", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 11, weight: .regular))
        hintIcon.contentTintColor = .tertiaryLabelColor
        hintIcon.translatesAutoresizingMaskIntoConstraints = false

        let hint = NSTextField(labelWithString: "点击右侧按键框后按下新组合（支持 F1–F19），按 Esc 取消。")
        hint.font = Layout.rowDetailFont
        hint.textColor = .tertiaryLabelColor
        hint.backgroundColor = .clear

        let hintStack = NSStackView(views: [hintIcon, hint])
        hintStack.orientation = .horizontal
        hintStack.spacing = 6
        hintStack.alignment = .centerY
        hintStack.edgeInsets = NSEdgeInsets(top: 0, left: 4, bottom: 0, right: 0)

        // 内置快捷键速查：双列三行紧凑卡片，所有 6 项一屏完整呈现
        let shortcutGridRows: [((String, String), (String, String))] = [
            (("切换标注工具", "1 – 7"), ("钉在桌面", "⌘ P")),
            (("撤销上一步", "⌘ Z"),   ("完成回车操作", "↩")),
            (("保存当前截图", "⌘ S"),  ("关闭当前窗口", "⌘ W")),
        ]
        let refRows = shortcutGridRows.map { left, right in
            makeDualShortcutRow(left: left, right: right)
        }
        let refSection = makeGroupedSection(title: "标注与窗口快捷键", rows: refRows)

        let mainStack = NSStackView(views: [globalSection, hintStack, refSection])
        mainStack.orientation = .vertical
        mainStack.spacing = 10
        mainStack.setCustomSpacing(20, after: hintStack)
        mainStack.alignment = .leading
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(mainStack)

        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: parent.topAnchor),
            mainStack.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            mainStack.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
            mainStack.bottomAnchor.constraint(equalTo: parent.bottomAnchor),

            globalSection.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            refSection.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
        ])
    }

    private func makeHotkeyRow(action: HotkeyManager.Action,
                               symbol: String,
                               tint: NSColor,
                               title: String,
                               subtitle: String,
                               defaultHint: String) -> NSView
    {
        let badge = TintedIconBadge(symbol: symbol, tint: tint, size: 30, symbolPointSize: 14, cornerRadius: 7)

        let recorder = HotkeyRecorderView(action: action)
        recorder.translatesAutoresizingMaskIntoConstraints = false
        recorder.widthAnchor.constraint(equalToConstant: 148).isActive = true
        recorder.heightAnchor.constraint(equalToConstant: 28).isActive = true
        recorder.onHotkeyRecorded = { [weak self] keyCode, modifiers in
            self?.hotkeyDidRecord(action: action, keyCode: keyCode, modifiers: modifiers)
        }
        hotkeyRecorderViews[action] = recorder

        let resetBtn = NSButton()
        resetBtn.bezelStyle = .rounded
        resetBtn.controlSize = .small
        resetBtn.image = NSImage(systemSymbolName: "arrow.counterclockwise", accessibilityDescription: "恢复默认")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 11, weight: .medium))
        resetBtn.imagePosition = .imageOnly
        resetBtn.title = ""
        resetBtn.toolTip = "恢复默认 (\(defaultHint))"
        resetBtn.tag = Int(action.rawValue)
        resetBtn.target = self
        resetBtn.action = #selector(resetHotkeyTapped(_:))
        resetBtn.translatesAutoresizingMaskIntoConstraints = false
        resetBtn.widthAnchor.constraint(equalToConstant: 26).isActive = true

        let controls = NSStackView(views: [recorder, resetBtn])
        controls.orientation = .horizontal
        controls.spacing = 6
        controls.alignment = .centerY

        return makeRow(label: title, subtitle: subtitle, leadingIcon: badge, control: controls)
    }

    /// 双列快捷键速查行（左列 + 细竖分隔线 + 右列）。
    private func makeDualShortcutRow(left: (String, String), right: (String, String)) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        func makeHalf(_ pair: (String, String)) -> NSView {
            let half = NSView()
            half.translatesAutoresizingMaskIntoConstraints = false

            let title = NSTextField(labelWithString: pair.0)
            title.font = Layout.rowFont
            title.textColor = .labelColor
            title.backgroundColor = .clear
            title.translatesAutoresizingMaskIntoConstraints = false
            half.addSubview(title)

            let badge = KeycapBadge(text: pair.1)
            half.addSubview(badge)

            NSLayoutConstraint.activate([
                title.leadingAnchor.constraint(equalTo: half.leadingAnchor, constant: Layout.cardPaddingX),
                title.centerYAnchor.constraint(equalTo: half.centerYAnchor),
                title.trailingAnchor.constraint(lessThanOrEqualTo: badge.leadingAnchor, constant: -8),

                badge.trailingAnchor.constraint(equalTo: half.trailingAnchor, constant: -Layout.cardPaddingX),
                badge.centerYAnchor.constraint(equalTo: half.centerYAnchor),
            ])
            return half
        }

        let leftHalf = makeHalf(left)
        let vSep = AppearanceAwareDivider(alpha: 0.65)
        vSep.translatesAutoresizingMaskIntoConstraints = false
        let rightHalf = makeHalf(right)

        row.addSubview(leftHalf)
        row.addSubview(vSep)
        row.addSubview(rightHalf)

        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(equalToConstant: 40),

            leftHalf.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            leftHalf.topAnchor.constraint(equalTo: row.topAnchor),
            leftHalf.bottomAnchor.constraint(equalTo: row.bottomAnchor),

            vSep.leadingAnchor.constraint(equalTo: leftHalf.trailingAnchor),
            vSep.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            vSep.widthAnchor.constraint(equalToConstant: 1),
            vSep.heightAnchor.constraint(equalToConstant: 20),

            rightHalf.leadingAnchor.constraint(equalTo: vSep.trailingAnchor),
            rightHalf.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            rightHalf.topAnchor.constraint(equalTo: row.topAnchor),
            rightHalf.bottomAnchor.constraint(equalTo: row.bottomAnchor),

            leftHalf.widthAnchor.constraint(equalTo: rightHalf.widthAnchor),
        ])
        return row
    }

    // MARK: - 关于

    private func setupAboutSection(in parent: NSView) {
        // 顶部品牌卡片
        let heroCard = GroupedCardView()
        heroCard.translatesAutoresizingMaskIntoConstraints = false

        let logo = NSImageView()
        logo.image = AppInfo.appIcon
        logo.imageScaling = .scaleProportionallyUpOrDown
        logo.translatesAutoresizingMaskIntoConstraints = false
        heroCard.addSubview(logo)

        let appName = NSTextField(labelWithString: AppInfo.name)
        appName.font = NSFont.systemFont(ofSize: 20, weight: .semibold)
        appName.textColor = .labelColor
        appName.backgroundColor = .clear

        let verPill = KeycapBadge(text: "v\(AppInfo.version) · Build \(AppInfo.build)")

        let nameRow = NSStackView(views: [appName, verPill])
        nameRow.orientation = .horizontal
        nameRow.spacing = 8
        nameRow.alignment = .centerY

        let desc = NSTextField(labelWithString: "轻盈快捷的 macOS 截图、标注与录屏工具，纯 Swift + AppKit 原生构建。")
        desc.font = Layout.subtitleFont
        desc.textColor = .secondaryLabelColor
        desc.backgroundColor = .clear
        desc.maximumNumberOfLines = 2
        desc.lineBreakMode = .byWordWrapping

        let checkBtn = NSButton(title: "检查更新…", target: self, action: #selector(checkUpdatesTapped))
        checkBtn.bezelStyle = .rounded
        checkBtn.controlSize = .small

        let textStack = NSStackView(views: [nameRow, desc, checkBtn])
        textStack.orientation = .vertical
        textStack.spacing = 6
        textStack.setCustomSpacing(10, after: desc)
        textStack.alignment = .leading
        textStack.translatesAutoresizingMaskIntoConstraints = false
        heroCard.addSubview(textStack)

        NSLayoutConstraint.activate([
            logo.leadingAnchor.constraint(equalTo: heroCard.leadingAnchor, constant: 18),
            logo.topAnchor.constraint(equalTo: heroCard.topAnchor, constant: 18),
            logo.widthAnchor.constraint(equalToConstant: 64),
            logo.heightAnchor.constraint(equalToConstant: 64),

            textStack.leadingAnchor.constraint(equalTo: logo.trailingAnchor, constant: 16),
            textStack.topAnchor.constraint(equalTo: heroCard.topAnchor, constant: 16),
            textStack.trailingAnchor.constraint(equalTo: heroCard.trailingAnchor, constant: -18),
            textStack.bottomAnchor.constraint(equalTo: heroCard.bottomAnchor, constant: -16),
            heroCard.bottomAnchor.constraint(greaterThanOrEqualTo: logo.bottomAnchor, constant: 18),
        ])

        // 运行环境分区
        let infoRows: [(String, String)] = [
            ("系统要求", "macOS 12.3+"),
            ("运行架构", Self.runtimeArchDescription),
            ("捕获引擎", "ScreenCaptureKit"),
        ]
        let rowViews = infoRows.map { item -> NSView in
            let valLabel = NSTextField(labelWithString: item.1)
            valLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            valLabel.textColor = .secondaryLabelColor
            valLabel.backgroundColor = .clear
            return makeRow(label: item.0, control: valLabel)
        }
        let infoSection = makeGroupedSection(title: "运行环境", rows: rowViews)

        let mainStack = NSStackView(views: [heroCard, infoSection])
        mainStack.orientation = .vertical
        mainStack.spacing = Layout.sectionGap
        mainStack.alignment = .leading
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(mainStack)

        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: parent.topAnchor),
            mainStack.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            mainStack.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
            mainStack.bottomAnchor.constraint(equalTo: parent.bottomAnchor),

            heroCard.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            infoSection.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
        ])
    }

    // MARK: - 事件处理

    @objc private func launchAtLoginChanged(_ sender: NSSwitch) {
        let enabled = sender.state == .on
        if enabled { LaunchAtLogin.enable() } else { LaunchAtLogin.disable() }
        UserDefaults.standard.set(enabled, forKey: UDKey.launchAtLogin)
    }

    @objc private func chooseSaveDirectory(_ sender: NSButton) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "选择"
        panel.message = "选择截图保存位置"
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            UserDefaults.standard.set(url.path, forKey: UDKey.saveDirectory)
            self?.savePathControl?.url = url
            self?.savePathControl?.toolTip = url.path
        }
    }

    @objc private func formatChanged(_ sender: NSPopUpButton) {
        let isJPEG = sender.indexOfSelectedItem == 1
        UserDefaults.standard.set(isJPEG ? "jpeg" : "png", forKey: UDKey.imageFormat)
        qualityRow?.isHidden = !isJPEG
    }

    @objc private func qualitySliderChanged(_ sender: NSSlider) {
        let quality = sender.doubleValue
        UserDefaults.standard.set(quality, forKey: UDKey.jpegQuality)
        qualityValueLabel?.stringValue = "\(Int(quality * 100))%"
    }

    @objc private func enterActionChanged(_ sender: NSPopUpButton) {
        let action: EnterAction = sender.indexOfSelectedItem == 1 ? .save : .copy
        UserDefaults.standard.set(action.rawValue, forKey: UDKey.enterAction)
    }

    @objc private func betaUpdatesChanged(_ sender: NSSwitch) {
        let enabled = sender.state == .on
        UserDefaults.standard.set(enabled, forKey: UDKey.betaUpdates)
        NotificationCenter.default.post(name: .betaChannelChanged, object: nil)
        UpdateChecker.shared.invalidateCacheForChannelChange()
        UpdateChecker.shared.checkManually { _ in }
    }

    @objc private func checkUpdatesTapped() {
        NotificationCenter.default.post(name: .updateCheckRequested, object: nil)
    }

    // MARK: - 悬停保持增强

    /// 辅助功能或输入监控任一被信任，全局 flagsChanged 监听（预冻结抢跑）即可工作。
    private static var isHoverEnhanceAvailable: Bool {
        AXIsProcessTrusted() || CGPreflightListenEventAccess()
    }

    @objc private func authorizeHoverEnhance(_ sender: NSButton) {
        PermissionAssistant.shared.present(
            panel: .accessibility,
            from: nil,
            onGranted: { [weak self] in
                self?.refreshHoverEnhanceRow()
            },
            onCancel: nil
        )
    }

    private func refreshHoverEnhanceRow() {
        let available = Self.isHoverEnhanceAvailable
        hoverStatusBadge?.setActive(available)
        hoverEnhanceButton?.isHidden = available
    }

    private func hotkeyDidRecord(action: HotkeyManager.Action,
                                 keyCode: UInt32,
                                 modifiers: NSEvent.ModifierFlags) {
        let carbonMods = HotkeyManager.carbonModifiers(from: modifiers)
        let result = HotkeyManager.shared.updateHotkey(action,
                                                       keyCode: keyCode,
                                                       modifiers: carbonMods)
        switch result {
        case .success:
            break
        case .failure(let err):
            switch err {
            case .conflict(let occupiedBy):
                let occupiedName = HotkeyManager.displayName(for: occupiedBy)
                hotkeyRecorderViews[action]?.resetDisplay()
                hotkeyRecorderViews[action]?.flashConflict(
                    message: "已被「\(occupiedName)」占用"
                )
            }
        }
    }

    @objc private func resetHotkeyTapped(_ sender: NSButton) {
        guard let action = HotkeyManager.Action(rawValue: UInt32(sender.tag)) else { return }
        let result = HotkeyManager.shared.resetToDefault(action)
        switch result {
        case .success:
            hotkeyRecorderViews[action]?.resetDisplay()
        case .failure(.conflict(let occupiedBy)):
            let name = HotkeyManager.displayName(for: occupiedBy)
            hotkeyRecorderViews[action]?.flashConflict(
                message: "已被「\(name)」占用"
            )
        }
    }
}

// MARK: - 状态指示胶囊（已启用 / 未启用）

private final class StatusPillBadge: NSView {
    private let dot = NSView()
    private let label = NSTextField(labelWithString: "")
    private var isActive: Bool

    init(active: Bool) {
        self.isActive = active
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous

        dot.translatesAutoresizingMaskIntoConstraints = false
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 3

        label.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        label.backgroundColor = .clear
        label.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView(views: [dot, label])
        stack.orientation = .horizontal
        stack.spacing = 5
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant: 6),
            dot.heightAnchor.constraint(equalToConstant: 6),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 3),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3),
        ])

        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func setActive(_ active: Bool) {
        isActive = active
        refresh()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }

    private func refresh() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            if isActive {
                label.stringValue = "已启用"
                label.textColor = .systemGreen
                dot.layer?.backgroundColor = NSColor.systemGreen.cgColor
                layer?.backgroundColor = NSColor.systemGreen.withAlphaComponent(isDark ? 0.16 : 0.12).cgColor
            } else {
                label.stringValue = "未启用"
                label.textColor = .secondaryLabelColor
                dot.layer?.backgroundColor = NSColor.tertiaryLabelColor.cgColor
                layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(isDark ? 0.08 : 0.06).cgColor
            }
        }
    }
}

// MARK: - 键帽 / 版本徽章

private final class KeycapBadge: NSView {
    private let label = NSTextField(labelWithString: "")

    init(text: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 5
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1

        label.stringValue = text
        label.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .medium)
        label.textColor = .secondaryLabelColor
        label.backgroundColor = .clear
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 2.5),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2.5),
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
            layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(isDark ? 0.07 : 0.05).cgColor
            layer?.borderColor = NSColor.separatorColor.withAlphaComponent(isDark ? 0.45 : 0.6).cgColor
        }
    }
}

// MARK: - 快捷键录制视图

final class HotkeyRecorderView: NSView {

    var onHotkeyRecorded: ((UInt32, NSEvent.ModifierFlags) -> Void)?

    let action: HotkeyManager.Action

    private var isRecording = false
    private var isHovered = false
    private var displayLabel: NSTextField!
    private var localMonitor: Any?
    private var trackingArea: NSTrackingArea?

    init(action: HotkeyManager.Action) {
        self.action = action
        super.init(frame: .zero)
        setupUI()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    deinit {
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    private func setupUI() {
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1

        let manager = HotkeyManager.shared
        let currentDisplay = KeyCodeMapping.displayString(
            keyCode: manager.keyCode(for: action),
            carbonModifiers: manager.modifiers(for: action))

        displayLabel = NSTextField(labelWithString: currentDisplay)
        displayLabel.font = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .medium)
        displayLabel.backgroundColor = .clear
        displayLabel.alignment = .center
        displayLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(displayLabel)

        NSLayoutConstraint.activate([
            displayLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            displayLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            displayLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 8),
            displayLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8),
        ])

        toolTip = "点击修改快捷键"
        applyIdleStyle()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        rebuildHoverTrackingArea(existing: &trackingArea,
                                 options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect, .cursorUpdate])
    }

    override func cursorUpdate(with event: NSEvent) { NSCursor.pointingHand.set() }
    override func mouseEntered(with event: NSEvent) { isHovered = true; if !isRecording { applyIdleStyle() } }
    override func mouseExited(with event: NSEvent)  { isHovered = false; if !isRecording { applyIdleStyle() } }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        if !isRecording { applyIdleStyle() }
    }

    private func applyIdleStyle() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            layer?.borderColor = (isHovered
                ? NSColor.controlAccentColor.withAlphaComponent(0.55)
                : NSColor.separatorColor.withAlphaComponent(isDark ? 0.55 : 0.75)).cgColor
            layer?.backgroundColor = (isHovered
                ? NSColor.labelColor.withAlphaComponent(isDark ? 0.08 : 0.04)
                : NSColor.controlBackgroundColor).cgColor
            displayLabel.textColor = .labelColor
        }
    }

    override func mouseDown(with event: NSEvent) {
        if isRecording { stopRecording() } else { startRecording() }
    }

    private func startRecording() {
        isRecording = true
        displayLabel.stringValue = "请按下快捷键…"
        effectiveAppearance.performAsCurrentDrawingAppearance {
            displayLabel.textColor = .controlAccentColor
            layer?.borderColor = NSColor.controlAccentColor.cgColor
            layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.10).cgColor
        }
        layer?.borderWidth = 1.5

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKeyEvent(event)
            return nil
        }
    }

    private func stopRecording() {
        isRecording = false
        layer?.borderWidth = 1
        applyIdleStyle()

        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }
    }

    private func handleKeyEvent(_ event: NSEvent) {
        if event.keyCode == kVK_Escape {
            stopRecording()
            let manager = HotkeyManager.shared
            displayLabel.stringValue = KeyCodeMapping.displayString(
                keyCode: manager.keyCode(for: action),
                carbonModifiers: manager.modifiers(for: action))
            return
        }

        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let hasModifier = modifiers.contains(.command) || modifiers.contains(.control) ||
                          modifiers.contains(.option) || modifiers.contains(.shift)

        let keyCode = UInt32(event.keyCode)
        if !hasModifier {
            guard Self.isFunctionKey(keyCode: keyCode) else { return }
        }

        let clean = modifiers.intersection([.command, .control, .option, .shift])
        displayLabel.stringValue = KeyCodeMapping.displayString(keyCode: keyCode, modifiers: clean)
        stopRecording()
        onHotkeyRecorded?(keyCode, clean)
    }

    private static func isFunctionKey(keyCode: UInt32) -> Bool {
        let fKeys: [Int] = [
            kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6,
            kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12,
            kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19,
        ]
        return fKeys.contains(Int(keyCode))
    }

    func resetDisplay() {
        let manager = HotkeyManager.shared
        displayLabel.stringValue = KeyCodeMapping.displayString(
            keyCode: manager.keyCode(for: action),
            carbonModifiers: manager.modifiers(for: action))
    }

    /// 冲突反馈：录制框红边 + 临时文案 + 自动复位为当前真实热键。
    func flashConflict(message: String) {
        let originalText = displayLabel.stringValue
        displayLabel.stringValue = message
        displayLabel.textColor = .systemRed
        layer?.borderColor = NSColor.systemRed.cgColor
        layer?.borderWidth = 1.5
        layer?.backgroundColor = NSColor.systemRed.withAlphaComponent(0.10).cgColor

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            guard let self = self else { return }
            self.displayLabel.stringValue = originalText
            self.layer?.borderWidth = 1
            self.applyIdleStyle()
        }
    }

    override var acceptsFirstResponder: Bool { true }
}
