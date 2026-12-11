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

    /// 官方生产版本号。实测（2026-12-11）：iOS 平台最低要 3.1.11，发 iOS_ilife798_3.1.10 会在 /acc/login 回「请升级最新版应用」；
    /// Android 平台 3.1.9 即可通过。故默认 3.1.11，UA 前缀 iOS。
    static var versionCode: String {
        get { store.string(forKey: "cfg.versionCode") ?? "3.1.11" }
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
        ("iOS", "3.1.11"),
        ("iOS", "3.1.12"),
        ("Android", "3.1.9"),
        ("Android", "3.1.10"),
        ("Android", "3.1.11"),
        ("iOS", "3.1.13"),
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

    /// 登录签名盐。官方 /acc/login 的查询串签名用：
    /// sign = md5("authCode=<短信码>&un=<手机号>" + 盐)，小写 hex。
    /// 该常量来自官方 iOS 客户端 3.1.9，已被真实服务端验证（drink_798 的签名规范文档）。
    static let loginSignSalt = "aB3dF6hJ9kL2nP5rT8wY1eG4iM7oQ0v"

    /// 登录请求的伪装身份：官方 iOS 客户端 3.1.9（登录与其他接口的身份不同，登录后 token 不受影响）
    static let loginVersion = "3.1.9"
    static let loginUserAgent = "iLife798/3.1.9 (iPhone; iOS 17.0; Scale/3.00) iOS_ilife798_3.1.9"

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
