import Foundation
import ServiceManagement

// MARK: - 开机自启动管理
/// macOS 13+ 使用 SMAppService；旧系统可在系统偏好设置的登录项中手动添加。
/// 不为兼容旧系统额外安装后台 agent 或请求 Automation 权限。
enum LaunchAtLogin {

    static var isSupported: Bool {
        if #available(macOS 13.0, *) { return true }
        return false
    }

    static var isEnabled: Bool {
        get {
            if #available(macOS 13.0, *) { return SMAppService.mainApp.status == .enabled }
            return false
        }
        set {
            if newValue { enable() } else { disable() }
        }
    }

    @discardableResult
    static func enable() -> Bool {
        guard #available(macOS 13.0, *) else { return false }
        do {
            try SMAppService.mainApp.register()
            return true
        } catch {
            NSLog("[LaunchAtLogin] 启用开机自启动失败: \(error.localizedDescription)")
            return false
        }
    }

    @discardableResult
    static func disable() -> Bool {
        guard #available(macOS 13.0, *) else { return false }
        do {
            try SMAppService.mainApp.unregister()
            return true
        } catch {
            NSLog("[LaunchAtLogin] 禁用开机自启动失败: \(error.localizedDescription)")
            return false
        }
    }

    @discardableResult
    static func toggle() -> Bool {
        isEnabled ? disable() : enable()
    }
}
