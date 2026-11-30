import AppKit
import Foundation

/// 系统设置里要引导用户去授权的具体隐私面板。
///
/// 按系统版本选择系统设置 / 系统偏好设置的 URL scheme，避免旧系统打不开新版面板。
enum PermissionPanel: String, CaseIterable, Sendable {
    case screenRecording = "Privacy_ScreenCapture"
    case accessibility = "Privacy_Accessibility"

    /// 中文标题。直接拼到「以授予……权限」文案里。
    var title: String {
        switch self {
        case .screenRecording: return "屏幕录制"
        case .accessibility: return "辅助功能"
        }
    }

    var settingsURL: URL {
        let pane: String
        if #available(macOS 13.0, *) {
            pane = "com.apple.settings.PrivacySecurity.extension"
        } else {
            pane = "com.apple.preference.security"
        }
        guard let url = URL(string: "x-apple.systempreferences:\(pane)?\(rawValue)") else {
            preconditionFailure("无效的系统设置 URL: \(rawValue)")
        }
        return url
    }
}
