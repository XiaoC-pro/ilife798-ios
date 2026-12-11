import UIKit
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var session: Session

    @AppStorage("cfg.gateway") private var gateway = "https://i.ilife798.com/api/v1"
    @AppStorage("cfg.versionCode") private var versionCode = "3.1.10"
    @AppStorage("cfg.uaPrefix") private var uaPrefix = "iOS"
    @AppStorage("cfg.signSalt") private var signSalt = ""
    @AppStorage("cfg.autoHeal") private var autoHeal = true

    var body: some View {
        NavigationStack {
            Form {
                Section("账号") {
                    LabeledContent("手机号", value: session.phone.isEmpty ? "—" : session.phone)
                    LabeledContent("UID", value: session.uid.isEmpty ? "—" : session.uid)
                    LabeledContent("设备通道", value: session.deviceToken.isEmpty ? "未登录" : "已登录")
                    LabeledContent("积分通道", value: session.pointsToken.isEmpty ? "未登录" : "已登录")
                    Button(role: .destructive) {
                        session.logout()
                    } label: {
                        Text("退出登录")
                    }
                }

                Section {
                    TextField("网关", text: $gateway)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                    TextField("版本号", text: $versionCode)
                        .autocorrectionDisabled()
                    Picker("UA 前缀", selection: $uaPrefix) {
                        Text("iOS").tag("iOS")
                        Text("Android").tag("Android")
                    }
                    TextField("积分签名盐", text: $signSalt)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    Toggle("版本被拒时自动重试", isOn: $autoHeal)
                } header: {
                    Text("接口参数")
                } footer: {
                    Text("当前 UA：\(AppConfig.userAgent)\n服务端 2026-10-20 起做版本核验。开启自动重试后，一旦回「请升级最新版app」，会按 iOS/Android × 3.1.9~3.1.20 逐个试，把通过的那组写回上面的版本号。\n网关填到 /api/v1 为止。")
                }

                Section {
                    NavigationLink {
                        LogView()
                    } label: {
                        Label("调试日志（\(session.logs.count)）", systemImage: "doc.text.magnifyingglass")
                    }
                    Button {
                        Task {
                            await session.refreshDevices()
                            session.banner = "已重新拉取设备"
                        }
                    } label: {
                        Label("重新拉取设备列表", systemImage: "arrow.triangle.2.circlepath")
                    }
                } header: {
                    Text("调试")
                }

                Section("关于") {
                    Text("iLife798 iOS 客户端 · 自签自用侧载包")
                        .font(.footnote)
                    Text("只实现登录、设备启停、钱包账单只读、积分（需盐）。侧载包不含支付宝/推送，银行级安全与官方端无关。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
        }
    }
}

struct LogView: View {
    @EnvironmentObject private var session: Session

    var body: some View {
        List {
            ForEach(Array(session.logs.enumerated()).reversed(), id: \.offset) { _, line in
                Text(line)
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
            }
        }
        .navigationTitle("调试日志")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("清空") { session.logs.removeAll() }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    UIPasteboard.general.string = session.logs.joined(separator: "\n")
                    session.banner = "日志已复制到剪贴板（\(session.logs.count) 行）"
                } label: {
                    Label("复制全部", systemImage: "doc.on.doc")
                }
                ShareLink(item: session.logs.joined(separator: "\n")) {
                    Label("分享", systemImage: "square.and.arrow.up")
                }
            }
        }
    }
}
