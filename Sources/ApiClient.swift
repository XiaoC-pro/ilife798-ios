import Foundation

// MARK: - 基础类型

enum Channel: String, CaseIterable, Identifiable {
    /// 设备控制通道（官方 App 通道）
    case device = "1,1"
    /// 积分/钱包通道（支付宝小程序通道）
    case points = "1,5"

    var id: String { rawValue }
    var title: String { self == .device ? "设备控制" : "积分" }
}

enum ApiError: LocalizedError {
    case network(String)
    case server(code: Int, msg: String)
    case decode

    var errorDescription: String? {
        switch self {
        case let .network(m): return "网络错误：\(m)"
        case let .server(code, msg):
            if code == -99 { return "登录状态已过期，请重新登录" }
            return msg.isEmpty ? "服务端错误码 \(code)" : "\(msg)（\(code)）"
        case .decode: return "返回数据无法解析"
        }
    }
}

struct Device: Identifiable {
    let id: String
    var name: String
    var geneStatus: Int
    var dtype: Int
    var status: Int

    var isRunning: Bool { geneStatus != 0 }
}

struct Bill: Identifiable {
    let id: String
    let msg: String
    let payment: Double
    let dir: Int
    let time: TimeInterval
    let status: Int
}

struct Mission: Identifiable {
    let adId: String
    let name: String
    let score: Int
    let limit: Int
    var done: Int
    let isSignIn: Bool

    var id: String { adId }
    var finished: Bool { done >= limit }
}

struct WalletSummary {
    var id = ""
    var eid = ""
    var name = "钱包"
    var cash = 0.0
    var gift = 0.0
    var total = 0.0
}

// MARK: - JSON 取值helper（服务端字段会漂，统一用宽松解析）

func jInt(_ v: Any?) -> Int? {
    if let i = v as? Int { return i }
    if let d = v as? Double { return Int(d) }
    if let n = v as? NSNumber { return n.intValue }
    if let s = v as? String { return Int(s) }
    return nil
}

func jDouble(_ v: Any?) -> Double? {
    if let d = v as? Double { return d }
    if let i = v as? Int { return Double(i) }
    if let n = v as? NSNumber { return n.doubleValue }
    if let s = v as? String { return Double(s) }
    return nil
}

func jStr(_ v: Any?) -> String? {
    if let s = v as? String { return s }
    if let n = v as? NSNumber { return n.stringValue }
    return nil
}

func jObj(_ v: Any?) -> [String: Any]? { v as? [String: Any] }
func jArr(_ v: Any?) -> [Any]? { v as? [Any] }

// MARK: - 客户端

final class ApiClient: @unchecked Sendable {
    static let shared = ApiClient()

    /// 调试日志回调（由 Session 注入，界面「日志」页可见每条请求/响应）
    var logger: ((String) -> Void)?

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 30
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: cfg)
    }()

    // MARK: 底层

    private func buildURL(_ path: String, _ query: [String: String]) -> URL? {
        var comps = URLComponents(string: AppConfig.gatewayTrimmed + (path.hasPrefix("/") ? path : "/" + path))
        if !query.isEmpty {
            comps?.queryItems = query
                .sorted { $0.key < $1.key }
                .map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        return comps?.url
    }

    private func decorate(
        _ request: inout URLRequest,
        channel: Channel,
        token: String?,
        body: [String: Any]?,
        combo: (ua: String, ver: String),
        omitAppType: Bool = false,
        fullUA: String? = nil
    ) throws {
        request.timeoutInterval = 20
        // 这几个头是 2026-10 官方强制版本核验后必须对齐的（见 life-798 PR #24）
        if let fullUA {
            request.setValue(fullUA, forHTTPHeaderField: "User-Agent")
        } else {
            request.setValue("\(combo.ua)_ilife798_\(combo.ver)", forHTTPHeaderField: "User-Agent")
        }
        request.setValue(combo.ver, forHTTPHeaderField: "VersionCode")
        // 登录必须伪装成官方 iOS 客户端，官方登录请求不带 ApplicationType
        if !omitAppType {
            request.setValue(channel.rawValue, forHTTPHeaderField: "ApplicationType")
        }
        request.setValue("zh-Hans-CN;q=1", forHTTPHeaderField: "Accept-Language")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token, !token.isEmpty {
            // 注意：裸 token，不加 Bearer 前缀
            request.setValue(token, forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        }
    }

    @discardableResult
    private func call(
        _ path: String,
        method: String = "GET",
        query: [String: String] = [:],
        body: [String: Any]? = nil,
        channel: Channel,
        token: String? = nil,
        lenient: Bool = false,
        combo forcedCombo: (ua: String, ver: String)? = nil,
        omitAppType: Bool = false,
        fullUA: String? = nil
    ) async throws -> [String: Any] {
        guard let url = buildURL(path, query) else {
            throw ApiError.network("网关地址不合法：\(AppConfig.gateway)")
        }
        let combo = forcedCombo ?? (ua: AppConfig.uaPrefix, ver: AppConfig.versionCode)
        var request = URLRequest(url: url)
        request.httpMethod = method
        try decorate(
            &request, channel: channel, token: token, body: body,
            combo: combo, omitAppType: omitAppType, fullUA: fullUA
        )

        logger?("→ \(method) \(path)\(query.isEmpty ? "" : "?" + query.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: "&"))  [UA \(combo.ua)_ilife798_\(combo.ver)]")

        let data: Data
        do {
            (data, _) = try await session.data(for: request)
        } catch {
            throw ApiError.network(error.localizedDescription)
        }

        let text = String(data: data, encoding: .utf8) ?? "<\(data.count) bytes>"
        logger?("← \(path) \(text.prefix(1200))")

        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            if lenient { return [:] }
            throw ApiError.decode
        }
        let code = jInt(obj["code"]) ?? -1
        if code != 0 {
            // 版本闸门：服务端回「请升级最新版app」。逐个试候选 (UA, 版本) 组合，成功的组合固化下来。
            if forcedCombo == nil, AppConfig.autoHeal, Self.looksLikeVersionGate(code: code, msg: jStr(obj["msg"]) ?? "") {
                if let healed = try? await heal(path: path, method: method, query: query, body: body,
                                                channel: channel, token: token, lenient: lenient) {
                    return healed
                }
            }
            throw ApiError.server(code: code, msg: jStr(obj["msg"]) ?? "")
        }
        return obj
    }

    /// 是否是「版本过低」类拒绝
    private static func looksLikeVersionGate(code: Int, msg: String) -> Bool {
        if msg.contains("升级") || msg.contains("最新版") { return true }
        return code == 1 && !msg.isEmpty
    }

    /// 依次尝试候选组合，第一个通过的写回配置并返回结果。
    private func heal(
        path: String,
        method: String,
        query: [String: String],
        body: [String: Any]?,
        channel: Channel,
        token: String?,
        lenient: Bool
    ) async throws -> [String: Any] {
        for (ua, ver) in AppConfig.healCombos {
            if ua == AppConfig.uaPrefix && ver == AppConfig.versionCode { continue }
            logger?("⚙ 版本核验被拒，改用 UA=\(ua) 版本=\(ver) 重试 \(path)")
            do {
                let obj = try await call(path, method: method, query: query, body: body,
                                         channel: channel, token: token, lenient: lenient,
                                         combo: (ua: ua, ver: ver))
                AppConfig.uaPrefix = ua
                AppConfig.versionCode = ver
                logger?("✓ 版本核验通过：UA=\(ua) 版本=\(ver)（已保存到设置）")
                return obj
            } catch let ApiError.server(code, msg) {
                // 关键：只要不再是「升级」类拒绝，就说明这组头已经过了版本闸门。
                // 比如回「短信验证码错误」，那是业务错误，不是版本错误 —— 必须固化这组头并把真实错误抛给界面。
                if !Self.looksLikeVersionGate(code: code, msg: msg) {
                    AppConfig.uaPrefix = ua
                    AppConfig.versionCode = ver
                    logger?("✓ 版本核验通过：UA=\(ua) 版本=\(ver)（真实返回：\(msg)，已保存到设置）")
                    throw ApiError.server(code: code, msg: msg)
                }
                continue
            } catch {
                continue
            }
        }
        throw ApiError.server(code: -1, msg: "版本核验未通过：服务端要求升级，候选组合均被拒")
    }

    // MARK: 登录

    // MARK: 登录前自检

    /// 把候选 (UA 前缀, 版本号) 组合逐个打到登录端点，原样返回服务端 code/msg。
    /// 用途：登录前就能看清「请升级最新版app」到底是哪组头触发的，无需 token。
    func probeLoginCombos(phone: String) async -> [String] {
        var out: [String] = []
        let p = phone.count == 11 ? phone : "13000000000"
        out.append("=== 自检开始 phone=\(p) 网关=\(AppConfig.gateway) ===")
        for (ua, ver) in AppConfig.healCombos {
            let r = await probe(path: "/acc/login/code",
                                body: ["un": p, "authCode": "0000", "s": "probe"],
                                ua: ua, ver: ver)
            out.append("login/code  \(ua)_ilife798_\(ver)  ->  \(r)")
        }
        for (ua, ver) in AppConfig.healCombos {
            let r = await probe(path: "/acc/login",
                                body: ["authCode": "000000", "un": p],
                                ua: ua, ver: ver)
            out.append("login       \(ua)_ilife798_\(ver)  ->  \(r)")
        }
        let cap = await probe(path: "/captcha/", body: nil, ua: "iOS", ver: AppConfig.versionCode,
                              query: ["s": "probe", "r": "1"])
        out.append("captcha     iOS_ilife798_\(AppConfig.versionCode)  ->  \(cap)")
        out.append("=== 自检结束 ===")
        return out
    }

    /// 单发一次请求，不走 call()（要保留非 0 code 的原文，不抛错也不自愈）
    private func probe(path: String, body: [String: Any]?, ua: String, ver: String,
                       query: [String: String] = [:]) async -> String {
        guard let url = buildURL(path, query) else { return "URL 非法" }
        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        req.httpMethod = body == nil && query.isEmpty ? "GET" : "POST"
        if body == nil { req.httpMethod = "GET" }
        req.setValue("\(ua)_ilife798_\(ver)", forHTTPHeaderField: "User-Agent")
        req.setValue(ver, forHTTPHeaderField: "VersionCode")
        req.setValue("1,1", forHTTPHeaderField: "ApplicationType")
        req.setValue("zh-Hans-CN;q=1", forHTTPHeaderField: "Accept-Language")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let body {
            req.httpBody = try? JSONSerialization.data(withJSONObject: body, options: [])
        }
        do {
            let (data, _) = try await session.data(for: req)
            if let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                return "code=\(jInt(obj["code"]) ?? -1) msg=\(jStr(obj["msg"]) ?? "")"
            }
            let t = String(data: data, encoding: .utf8) ?? "<\(data.count) bytes>"
            return "bytes=\(data.count) \(t.prefix(60))"
        } catch {
            return "网络错误 \(error.localizedDescription)"
        }
    }

    /// 图形验证码（PNG/JPEG 字节流）
    func captchaData(key: String) async throws -> Data {
        let stamp = String(Int(Date().timeIntervalSince1970 * 1000))
        guard let url = buildURL("/captcha/", ["s": key, "r": stamp]) else {
            throw ApiError.network("网关地址不合法")
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue(AppConfig.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(AppConfig.versionCode, forHTTPHeaderField: "VersionCode")
        request.setValue("1,1", forHTTPHeaderField: "ApplicationType")
        logger?("→ GET /captcha/?s=\(key)")
        do {
            let (data, _) = try await session.data(for: request)
            logger?("← /captcha/ \(data.count) bytes")
            guard !data.isEmpty else { throw ApiError.decode }
            return data
        } catch let e as ApiError {
            throw e
        } catch {
            throw ApiError.network(error.localizedDescription)
        }
    }

    /// 发短信验证码：body {"un": 手机号, "authCode": 图形码, "s": 验证码 key}
    func sendSmsCode(phone: String, graphCode: String, captchaKey: String) async throws -> String {
        let body: [String: Any] = ["un": phone, "authCode": graphCode, "s": captchaKey]
        let obj = try await call("/acc/login/code", method: "POST", body: body, channel: .device, lenient: true)
        return jStr(obj["msg"]) ?? "验证码已发送"
    }

    /// 登录：服务端对 /acc/login 强制验签（2026-11 起）。
    /// 已对真实服务端验证过的形态：
    ///   POST /acc/login?sign=<md5>           ← 查询串只有 sign
    ///   body {"authCode": <短信码>, "un": <手机号>}   ← 不能带 openCode / cid
    ///   头：唯一可用身份是官方 iOS 客户端
    ///       User-Agent: iLife798/3.1.9 (iPhone; iOS 17.0; Scale/3.00) iOS_ilife798_3.1.9
    ///       VersionCode: 3.1.9，且不要发 ApplicationType
    ///   sign = md5("authCode=<短信码>&un=<手机号>" + 登录盐)  小写 hex
    func login(phone: String, smsCode: String, channel: Channel) async throws -> (token: String, uid: String) {
        let raw = "authCode=\(smsCode)&un=\(phone)" + AppConfig.loginSignSalt
        let sign = Signer.md5(raw)
        let body: [String: Any] = ["authCode": smsCode, "un": phone]
        let obj = try await call(
            "/acc/login",
            method: "POST",
            query: ["sign": sign],
            body: body,
            channel: channel,
            combo: ("iOS", AppConfig.loginVersion),
            omitAppType: true,
            fullUA: AppConfig.loginUserAgent
        )
        let al = jObj(jObj(obj["data"])?["al"])
        let token = jStr(al?["token"]) ?? ""
        let uid = jStr(al?["uid"]) ?? ""
        guard !token.isEmpty else {
            throw ApiError.server(code: -1, msg: jStr(obj["msg"]) ?? "登录返回缺少 token")
        }
        return (token, uid)
    }

    // MARK: 设备

    func master(token: String) async throws -> (accountId: String, devices: [Device]) {
        let obj = try await call("/ui/app/master", channel: .device, token: token)
        let data = jObj(obj["data"]) ?? [:]
        let accountId = jStr(jObj(data["account"])?["id"]) ?? ""
        var list: [Device] = []
        for item in jArr(data["favos"]) ?? [] {
            guard let d = jObj(item) else { continue }
            let id = jStr(d["id"]) ?? ""
            if id.isEmpty { continue }
            list.append(
                Device(
                    id: id,
                    name: jStr(d["name"]) ?? "设备",
                    geneStatus: jInt(jObj(d["gene"])?["status"]) ?? 0,
                    dtype: jInt(jObj(d["bm"])?["dtype"]) ?? 0,
                    status: jInt(d["status"]) ?? 0
                )
            )
        }
        return (accountId, list)
    }

    /// 启动设备。cnt=1 是 2026-10 之后必须带上的参数，缺了会被判「请升级最新版app」
    func devStart(token: String, did: String) async throws -> String {
        let query = [
            "did": did,
            "upgrade": "true",
            "ptype": "91",
            "args": "",
            "rcp": "false",
            "cnt": "1",
        ]
        let obj = try await call("/dev/start", query: query, channel: .device, token: token)
        return jStr(obj["msg"]) ?? "已启动"
    }

    func devEnd(token: String, did: String) async throws -> String {
        let obj = try await call("/dev/end", query: ["did": did], channel: .device, token: token)
        return jStr(obj["msg"]) ?? "已停止"
    }

    /// 添加/取消收藏设备（扫码后用它把设备挂到账号下）
    func devFavo(token: String, did: String, remove: Bool) async throws {
        _ = try await call(
            "/dev/favo",
            query: ["did": did, "remove": remove ? "1" : "0"],
            channel: .device,
            token: token
        )
    }

    func devStatus(token: String, did: String) async throws -> (status: Int, geneStatus: Int) {
        let obj = try await call(
            "/ui/app/dev/status",
            query: ["did": did, "more": "false"],
            channel: .device,
            token: token
        )
        let dev = jObj(jObj(obj["data"])?["device"]) ?? [:]
        return (jInt(dev["status"]) ?? 0, jInt(jObj(dev["gene"])?["status"]) ?? 0)
    }

    /// 二维码 id → 设备 id
    func qrUse(token: String, qrId: String) async throws -> String {
        let obj = try await call("/qr/use", query: ["id": qrId], channel: .device, token: token)
        return jStr(jObj(jObj(obj["data"])?["dev"])?["id"]) ?? ""
    }

    // MARK: 钱包 / 账单

    func wallet(token: String) async throws -> WalletSummary {
        let obj = try await call("/acc/wallet/owner", query: ["all": "true"], channel: .device, token: token)
        let data = jObj(obj["data"]) ?? [:]
        var summary = WalletSummary()
        let aw = jObj(data["aw"])
        let eps = (jArr(data["eps"]) ?? []).compactMap { jObj($0) }
        let picked = aw ?? eps.first
        guard let w = picked else { return summary }
        let ep = jObj(w["ep"])
        summary.id = jStr(w["id"]) ?? ""
        summary.eid = jStr(ep?["id"]) ?? ""
        summary.name = jStr(ep?["name"]) ?? "钱包"
        summary.cash = jDouble(w["olCash"]) ?? 0
        summary.gift = jDouble(w["olGift"]) ?? 0
        summary.total = jDouble(w["total"]) ?? (summary.cash + summary.gift)
        return summary
    }

    func bills(token: String, page: Int = 0, size: Int = 20) async throws -> [Bill] {
        let query = [
            "page": String(page),
            "size": String(size),
            "hasCount": page == 0 ? "true" : "false",
            "status": "3",
        ]
        let obj = try await call("/bill/lst-owner", query: query, channel: .device, token: token)
        var list: [Bill] = []
        for item in jArr(obj["data"]) ?? [] {
            guard let d = jObj(item) else { continue }
            let id = jStr(d["id"]) ?? ""
            if id.isEmpty { continue }
            list.append(
                Bill(
                    id: id,
                    msg: jStr(d["msg"]) ?? "账单",
                    payment: jDouble(d["payment"]) ?? 0,
                    dir: jInt(d["dir"]) ?? 1,
                    time: jDouble(d["utime"]) ?? jDouble(d["ctime"]) ?? 0,
                    status: jInt(d["status"]) ?? 0
                )
            )
        }
        return list
    }

    // MARK: 积分

    func missions(token: String) async throws -> (valid: Int, total: Int, list: [Mission]) {
        let obj = try await call("/acc/score/mission-lst", channel: .points, token: token)
        let data = jObj(obj["data"]) ?? [:]
        let acc = jObj(data["accScoreRsp"]) ?? [:]
        let valid = jInt(acc["validScore"]) ?? 0
        let total = jInt(acc["totalScore"]) ?? 0

        var doneMap: [String: Int] = [:]
        for item in jArr(acc["limits"]) ?? [] {
            guard let d = jObj(item) else { continue }
            let refId = jStr(d["refId"]) ?? ""
            if !refId.isEmpty { doneMap[refId] = jInt(d["limit"]) ?? 0 }
        }

        var list: [Mission] = []
        var seen = Set<String>()
        for item in jArr(data["missions"]) ?? [] {
            guard let d = jObj(item) else { continue }
            let refId = jStr(d["refId"]) ?? ""
            if refId.isEmpty || !seen.insert(refId).inserted { continue }
            let limit = jInt(d["limit"]) ?? 0
            if limit <= 0 { continue }
            let rawDone = doneMap[refId] ?? 0
            list.append(
                Mission(
                    adId: refId,
                    name: jStr(d["name"]) ?? jStr(d["title"]) ?? "任务",
                    score: jInt(d["score"]) ?? 0,
                    limit: limit,
                    done: rawDone < 0 ? limit : rawDone,
                    isSignIn: false
                )
            )
        }

        let daily = jObj(data["dailyRSP"])
        if let daily, let adId = jStr(daily["adId"]), !adId.isEmpty {
            let week = jInt(jObj(acc["daily"])?["week"]) ?? 0
            list.insert(
                Mission(
                    adId: adId,
                    name: "每日签到",
                    score: jInt(daily["score"]) ?? 5,
                    limit: 1,
                    done: (week & 1) == 1 ? 1 : 0,
                    isSignIn: true
                ),
                at: 0
            )
        }
        return (valid, total, list)
    }

    func execMission(token: String, uid: String, adId: String) async throws -> String {
        guard let sign = Signer.sign(adId: adId, token: token, uid: uid) else {
            throw ApiError.server(code: -1, msg: "缺少积分签名盐，请到设置里填写后重试")
        }
        let body: [String: Any] = ["adId": adId, "type": 101]
        let obj = try await call(
            "/acc/score/score-send",
            method: "POST",
            query: ["sign": sign, "s": "true"],
            body: body,
            channel: .points,
            token: token
        )
        return jStr(obj["msg"]) ?? "已完成"
    }

    func signIn(token: String, uid: String, weekDay: Int, adId: String) async throws -> String {
        guard let sign = Signer.sign(adId: adId, token: token, uid: uid) else {
            throw ApiError.server(code: -1, msg: "缺少积分签名盐，请到设置里填写后重试")
        }
        let body: [String: Any] = ["weekDay": weekDay, "adId": adId]
        let obj = try await call(
            "/acc/score/score-send",
            method: "POST",
            query: ["sign": sign, "s": "true"],
            body: body,
            channel: .points,
            token: token
        )
        return jStr(obj["msg"]) ?? "签到成功"
    }
}
