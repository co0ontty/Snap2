import AppKit

/// 自动更新过程的进度窗口：下载 → 解压 → 等待用户确认重启。
final class UpdateProgressWindow: NSWindowController {

    private let titleLabel = NSTextField(labelWithString: "")
    private let detailLabel = NSTextField(labelWithString: "")
    private let progress = NSProgressIndicator()
    private let cancelButton = NSButton(title: "取消", target: nil, action: nil)

    var onCancel: (() -> Void)?

    init() {
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 146),
            styleMask: [.titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "\(AppInfo.name) 更新"
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.backgroundColor = .windowBackgroundColor
        win.level = .floating
        super.init(window: win)

        buildLayout()
        cancelButton.target = self
        cancelButton.action = #selector(cancelTapped)
    }

    required init?(coder: NSCoder) { fatalError() }

    private func buildLayout() {
        guard let content = window?.contentView else { return }

        let icon = NSImageView()
        icon.image = AppInfo.appIcon
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = NSFont.systemFont(ofSize: 13.5, weight: .semibold)
        titleLabel.textColor = .labelColor
        titleLabel.backgroundColor = .clear

        detailLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.backgroundColor = .clear

        progress.isIndeterminate = false
        progress.minValue = 0
        progress.maxValue = 1
        progress.style = .bar
        progress.translatesAutoresizingMaskIntoConstraints = false

        cancelButton.bezelStyle = .rounded
        cancelButton.controlSize = .small

        let rightStack = NSStackView(views: [titleLabel, progress, detailLabel])
        rightStack.orientation = .vertical
        rightStack.alignment = .leading
        rightStack.spacing = 7
        rightStack.translatesAutoresizingMaskIntoConstraints = false

        let headerRow = NSStackView(views: [icon, rightStack])
        headerRow.orientation = .horizontal
        headerRow.alignment = .top
        headerRow.spacing = 14
        headerRow.translatesAutoresizingMaskIntoConstraints = false

        let buttonRow = NSStackView()
        buttonRow.orientation = .horizontal
        buttonRow.alignment = .centerY
        buttonRow.translatesAutoresizingMaskIntoConstraints = false
        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        buttonRow.addArrangedSubview(spacer)
        buttonRow.addArrangedSubview(cancelButton)

        let root = NSStackView(views: [headerRow, buttonRow])
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 14
        root.edgeInsets = NSEdgeInsets(top: 26, left: 20, bottom: 16, right: 20)
        root.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(root)

        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 42),
            icon.heightAnchor.constraint(equalToConstant: 42),

            root.topAnchor.constraint(equalTo: content.topAnchor),
            root.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            root.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: content.trailingAnchor),

            headerRow.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -40),
            progress.widthAnchor.constraint(equalTo: rightStack.widthAnchor),
            buttonRow.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -40),
        ])
    }

    func showCentered() {
        guard let win = window else { return }
        win.center()
        showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func setDownloading(received: Int64, total: Int64) {
        titleLabel.stringValue = "正在下载新版本…"
        if total > 0 {
            let ratio = max(0, min(1, Double(received) / Double(total)))
            progress.isIndeterminate = false
            progress.doubleValue = ratio
            detailLabel.stringValue = "\(formatBytes(received)) / \(formatBytes(total))（\(Int(ratio * 100))%）"
        } else {
            progress.isIndeterminate = true
            progress.startAnimation(nil)
            detailLabel.stringValue = "已下载 \(formatBytes(received))"
        }
    }

    func setExtracting() {
        titleLabel.stringValue = "正在解压更新…"
        detailLabel.stringValue = "正在准备新版本，请稍候"
        progress.isIndeterminate = true
        progress.startAnimation(nil)
    }

    @objc private func cancelTapped() {
        onCancel?()
        close()
    }

    private func formatBytes(_ n: Int64) -> String {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useMB, .useKB]
        f.countStyle = .file
        return f.string(fromByteCount: n)
    }
}
