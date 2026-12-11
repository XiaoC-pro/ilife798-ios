import Foundation

/// 运行时可改的构建参数。
/// 默认值来自公开情报（life-798 PR #24 / deerlu / KMP 客户端），全部可在 App 内「设置」里改，
/// 不用重新编译就能试不同的网关、版本号、通道。
enum AppConfig {
    private static let store = UserDefaults.standard

    /// 官方网关：官网接口前缀 /api/v1，实测 https://i.ilife798.com/api/v1/ui/app/master 返回 {"code":0}
    static var gateway: String {
        get { store.string(forKey: "cfg.gateway") ?? "https://i.ilife798.com/api/v1" }
        set { store.set(newValue, forKey: "cfg.gateway") }
    }

    /// 官方生产版本号。2026-10-20 起服务端强制核验，低于 3.1.9 的 /dev/start 会回「请升级最新版app」
    /// 本包默认对齐 3.1.10（改这里 + 设置页默认值，装到手机上显示的版本号见 project.yml 的 MARKETING_VERSION）
    static var versionCode: String {
        get { store.string(forKey: "cfg.versionCode") ?? "3.1.10" }
        set { store.set(newValue, forKey: "cfg.versionCode") }
    }

    /// UA 前缀：Android 或 iOS
    static var uaPrefix: String {
        get { store.string(forKey: "cfg.uaPrefix") ?? "iOS" }
        set { store.set(newValue, forKey: "cfg.uaPrefix") }
    }

    static var userAgent: String { "\(uaPrefix)_ilife798_\(versionCode)" }

    /// 服务端版本闸门自愈：被「请升级最新版app」拒绝时，按顺序试这些 (UA 前缀, 版本号) 组合，
    /// 第一个通过的组合会被写回 uaPrefix/versionCode 并持久化，之后的请求都用它。
    static let healCombos: [(String, String)] = [
        ("iOS", "3.1.10"),
        ("Android", "3.1.9"),
        ("Android", "3.1.10"),
        ("iOS", "3.1.11"),
        ("Android", "3.1.11"),
        ("iOS", "3.1.12"),
        ("Android", "3.1.12"),
        ("iOS", "3.1.20"),
        ("Android", "3.1.20"),
    ]

    /// 是否启用自动自愈（设置页可关，关掉后完全按手填的 UA/版本号发请求）
    static var autoHeal: Bool {
        get { (store.object(forKey: "cfg.autoHeal") as? Bool) ?? true }
        set { store.set(newValue, forKey: "cfg.autoHeal") }
    }

    /// 积分签名盐：服务端只对 acc/score/score-send 强制验签，盐不在任何公开仓库里。
    /// 留空 → App 会禁用积分执行并给出提示，设备/账单链路不受影响。
    static var signSalt: String {
        get { store.string(forKey: "cfg.signSalt") ?? "" }
        set { store.set(newValue, forKey: "cfg.signSalt") }
    }

    static var gatewayTrimmed: String {
        var g = gateway.trimmingCharacters(in: .whitespacesAndNewlines)
        while g.hasSuffix("/") { g.removeLast() }
        return g
    }

    static func resetToDefault() {
        store.removeObject(forKey: "cfg.gateway")
        store.removeObject(forKey: "cfg.versionCode")
        store.removeObject(forKey: "cfg.uaPrefix")
    }
}
