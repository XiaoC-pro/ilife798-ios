import Foundation

extension DateFormatter {
    static let hhmmss: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()
}

@MainActor
final class Session: ObservableObject {
    @Published var deviceToken: String
    @Published var pointsToken: String
    @Published var uid: String
    @Published var phone: String

    @Published var accountId = ""
    @Published var devices: [Device] = []
    @Published var wallet: WalletSummary?
    @Published var bills: [Bill] = []
    @Published var missions: [Mission] = []
    @Published var pointsValid = 0
    @Published var pointsTotal = 0

    @Published var busy = false
    @Published var banner: String?
    @Published var logs: [String] = []
    /// 最近一条与服务端版本/升级相关的原文（登录页直接显示，不用翻日志）
    @Published var lastFail: String = ""

    private let store = UserDefaults.standard

    init() {
        logs = store.stringArray(forKey: "log.lines") ?? []
        lastFail = store.string(forKey: "log.lastFail") ?? ""
        deviceToken = store.string(forKey: "auth.deviceToken") ?? ""
        pointsToken = store.string(forKey: "auth.pointsToken") ?? ""
        uid = store.string(forKey: "auth.uid") ?? ""
        phone = store.string(forKey: "auth.phone") ?? ""

        ApiClient.shared.logger = { [weak self] line in
            Task { @MainActor in self?.append(log: line) }
        }
    }

    var isLoggedIn: Bool { !deviceToken.isEmpty }
    var hasPoints: Bool { !pointsToken.isEmpty }

    // MARK: 持久化

    private func persist() {
        store.set(deviceToken, forKey: "auth.deviceToken")
        store.set(pointsToken, forKey: "auth.pointsToken")
        store.set(uid, forKey: "auth.uid")
        store.set(phone, forKey: "auth.phone")
    }

    func logout() {
        deviceToken = ""
        pointsToken = ""
        uid = ""
        accountId = ""
        devices = []
        bills = []
        missions = []
        wallet = nil
        pointsValid = 0
        pointsTotal = 0
        persist()
        append(log: "已退出登录")
    }

    func append(log line: String) {
        let stamp = DateFormatter.hhmmss.string(from: Date())
        logs.append("[\(stamp)] \(line)")
        if logs.count > 400 { logs.removeFirst(logs.count - 400) }
        store.set(logs, forKey: "log.lines")
        if line.contains("升级") || line.contains("最新版") {
            lastFail = "[\(stamp)] \(line)"
            store.set(lastFail, forKey: "log.lastFail")
        }
    }

    // MARK: 登录

    func login(phone: String, smsCode: String, channel: Channel) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            let result = try await ApiClient.shared.login(phone: phone, smsCode: smsCode, channel: channel)
            self.phone = phone
            uid = result.uid
            if channel == .device {
                deviceToken = result.token
            } else {
                pointsToken = result.token
            }
            persist()
            banner = "\(channel.title)通道登录成功"
            if channel == .device {
                await refreshDevices()
            } else {
                await refreshMissions()
            }
            return true
        } catch {
            banner = error.localizedDescription
            return false
        }
    }

    // MARK: 设备

    func refreshDevices() async {
        guard isLoggedIn else { return }
        do {
            let result = try await ApiClient.shared.master(token: deviceToken)
            accountId = result.accountId
            // 保留本地已知的运行态，避免刷新瞬间 UI 抖动
            let old = Dictionary(devices.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            devices = result.devices.map { d in
                var merged = d
                if let prev = old[d.id], d.geneStatus == 0 { merged.geneStatus = prev.geneStatus }
                return merged
            }
        } catch {
            banner = error.localizedDescription
        }
    }

    /// 开始洗浴 = GET /dev/start
    func start(_ device: Device) async {
        guard isLoggedIn, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let msg = try await ApiClient.shared.devStart(token: deviceToken, did: device.id)
            banner = "\(device.name)：\(msg)"
            append(log: "启动 \(device.name) 成功")
            await refreshDevices()
        } catch {
            banner = error.localizedDescription
            await refreshDevices()
        }
    }

    /// 结束洗浴 = GET /dev/end
    func stop(_ device: Device) async {
        guard isLoggedIn, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let msg = try await ApiClient.shared.devEnd(token: deviceToken, did: device.id)
            banner = "\(device.name)：\(msg)"
            append(log: "停止 \(device.name) 成功")
            await refreshDevices()
        } catch {
            banner = error.localizedDescription
            await refreshDevices()
        }
    }

    func refreshStatus(_ device: Device) async {
        guard isLoggedIn else { return }
        do {
            let s = try await ApiClient.shared.devStatus(token: deviceToken, did: device.id)
            if let idx = devices.firstIndex(where: { $0.id == device.id }) {
                devices[idx].status = s.status
                devices[idx].geneStatus = s.geneStatus
            }
        } catch {
            banner = error.localizedDescription
        }
    }

    func refreshAllStatus() async {
        for d in devices {
            await refreshStatus(d)
        }
    }

    func addByQRCode(_ raw: String) async -> String {
        guard isLoggedIn else { return "请先登录" }
        let qrId = raw.split(separator: "/").last.map(String.init) ?? raw
        do {
            let did = try await ApiClient.shared.qrUse(token: deviceToken, qrId: qrId)
            guard !did.isEmpty else { return "二维码已失效" }
            try await ApiClient.shared.devFavo(token: deviceToken, did: did, remove: false)
            await refreshDevices()
            return "已添加设备 \(did)"
        } catch {
            return error.localizedDescription
        }
    }

    // MARK: 钱包

    func refreshWallet() async {
        guard isLoggedIn else { return }
        do {
            wallet = try await ApiClient.shared.wallet(token: deviceToken)
        } catch {
            banner = error.localizedDescription
        }
    }

    func refreshBills() async {
        guard isLoggedIn else { return }
        do {
            bills = try await ApiClient.shared.bills(token: deviceToken)
        } catch {
            banner = error.localizedDescription
        }
    }

    // MARK: 积分

    func refreshMissions() async {
        guard hasPoints else { return }
        do {
            let r = try await ApiClient.shared.missions(token: pointsToken)
            pointsValid = r.valid
            pointsTotal = r.total
            missions = r.list
        } catch {
            banner = error.localizedDescription
        }
    }

    func run(_ mission: Mission) async {
        guard hasPoints, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let msg: String
            if mission.isSignIn {
                let weekday = Calendar.current.component(.weekday, from: Date()) - 1
                msg = try await ApiClient.shared.signIn(
                    token: pointsToken, uid: uid, weekDay: weekday, adId: mission.adId
                )
            } else {
                msg = try await ApiClient.shared.execMission(token: pointsToken, uid: uid, adId: mission.adId)
            }
            banner = msg
            await refreshMissions()
        } catch {
            banner = error.localizedDescription
        }
    }
}
