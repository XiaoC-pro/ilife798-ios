import SwiftUI

struct LoginView: View {
    @EnvironmentObject private var session: Session

    @State private var phone = ""
    @State private var graphCode = ""
    @State private var smsCode = ""
    @State private var channel: Channel = .device
    @State private var captchaKey = ""
    @State private var captchaImage: UIImage?
    @State private var countdown = 0
    @State private var sending = false
    @State private var fetchingCaptcha = false
    @State private var showLogs = false
    @State private var showSettings = false
    @State private var probing = false

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("手机号", text: $phone)
                        .keyboardType(.numberPad)
                        .textContentType(.telephoneNumber)

                    HStack(spacing: 12) {
                        TextField("图形验证码", text: $graphCode)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)

                        Button {
                            Task { await loadCaptcha() }
                        } label: {
                            Group {
                                if let image = captchaImage {
                                    Image(uiImage: image).resizable().scaledToFit()
                                } else {
                                    ProgressView()
                                }
                            }
                            .frame(width: 96, height: 36)
                            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .disabled(fetchingCaptcha)
                    }

                    HStack {
                        TextField("短信验证码", text: $smsCode)
                            .keyboardType(.numberPad)
                            .textContentType(.oneTimeCode)

                        Button(countdown > 0 ? "\(countdown)s" : "获取") {
                            Task { await sendCode() }
                        }
                        .disabled(countdown > 0 || sending)
                    }
                } header: {
                    Text("登录")
                } footer: {
                    Text("验证码先填空 → 图形码必须和当前图片对应，否则服务端回 -100 系统错误。")
                }

                Section("通道") {
                    Picker("通道", selection: $channel) {
                        ForEach(Channel.allCases) { c in
                            Text(c.title).tag(c)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(channel == .device
                         ? "设备控制走 ApplicationType 1,1：设备列表、开始/结束洗浴、账单。"
                         : "积分走 ApplicationType 1,5：任务与签到，需要另外的短信码登录一次。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Button {
                        Task {
                            let ok = await session.login(phone: phone, smsCode: smsCode, channel: channel)
                            if ok {
                                phone = ""
                                smsCode = ""
                                graphCode = ""
                            }
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if session.busy { ProgressView() } else { Text("登录").bold() }
                            Spacer()
                        }
                    }
                    .disabled(phone.count != 11 || smsCode.isEmpty || session.busy)
                }

                Section {
                    Text("服务器：\(AppConfig.gateway)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text("UA：\(AppConfig.userAgent) · 版本核验 \(AppConfig.versionCode)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if !session.lastFail.isEmpty {
                        Text("最近服务端拒绝：\(session.lastFail)")
                            .font(.caption2)
                            .foregroundStyle(.red)
                            .textSelection(.enabled)
                    }
                }

                Section {
                    Button {
                        Task {
                            probing = true
                            let lines = await ApiClient.shared.probeLoginCombos(phone: phone)
                            for line in lines { session.append(log: line) }
                            probing = false
                            showLogs = true
                        }
                    } label: {
                        HStack {
                            Label("登录接口自检（18 组 UA × 版本）", systemImage: "stethoscope")
                            Spacer()
                            if probing { ProgressView() }
                        }
                    }
                    .disabled(probing)

                    Button {
                        showLogs = true
                    } label: {
                        Label("调试日志（\(session.logs.count)）", systemImage: "doc.text.magnifyingglass")
                    }

                    Button {
                        showSettings = true
                    } label: {
                        Label("设置（网关 / 版本号 / UA）", systemImage: "gearshape.fill")
                    }
                } header: {
                    Text("登录前也能用")
                } footer: {
                    Text("被「请升级最新版app」拦住时，先点自检，再把日志复制出来——里面每组头的服务端原文都在。")
                }
            }
            .navigationTitle("iLife 798")
            .task { await loadCaptcha() }
            .sheet(isPresented: $showLogs) {
                NavigationStack { LogView().environmentObject(session) }
            }
            .sheet(isPresented: $showSettings) {
                NavigationStack { SettingsView().environmentObject(session) }
            }
            .onReceive(ticker) { _ in
                if countdown > 0 { countdown -= 1 }
            }
        }
    }

    private func loadCaptcha() async {
        fetchingCaptcha = true
        defer { fetchingCaptcha = false }
        let key = String((0..<10).map { _ in "0123456789abcdef".randomElement()! })
        do {
            let data = try await ApiClient.shared.captchaData(key: key)
            captchaKey = key
            captchaImage = UIImage(data: data)
        } catch {
            session.banner = error.localizedDescription
        }
    }

    private func sendCode() async {
        guard phone.count == 11 else {
            session.banner = "手机号格式不对"
            return
        }
        guard !graphCode.isEmpty, !captchaKey.isEmpty else {
            session.banner = "先填图形验证码"
            return
        }
        sending = true
        defer { sending = false }
        do {
            let msg = try await ApiClient.shared.sendSmsCode(
                phone: phone, graphCode: graphCode, captchaKey: captchaKey
            )
            session.banner = msg
            countdown = 60
        } catch {
            session.banner = error.localizedDescription
            await loadCaptcha()
        }
    }
}
