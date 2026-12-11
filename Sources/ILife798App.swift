import SwiftUI

@main
struct ILife798App: App {
#if STAGE_A
    // 诊断 Stage A：编译全部源码、链接全部系统框架，但不创建 Session，也不渲染任何正式界面。
    // 能打开 -> 模块/静态初始化这一层没问题，问题在正式界面代码里。
    var body: some Scene {
        WindowGroup { StageProbe(text: "STAGE A 打开正常") }
    }
#elseif STAGE_B
    // 诊断 Stage B：创建 Session（会触发 ApiClient.shared / URLSession / UserDefaults），
    // 但不渲染 RootView。闪退 -> 静态初始化层；能打开 -> 问题在 RootView 子树（LoginView/TabView/BannerHost）。
    @StateObject private var session = Session()

    var body: some Scene {
        WindowGroup {
            StageProbe(text: "STAGE B 打开正常 · 登录态 "
                       + (session.isLoggedIn ? "已登录" : "未登录"))
        }
    }
#else
    @StateObject private var session = Session()

    var body: some Scene {
        WindowGroup {
            // 注意顺序：.environmentObject 必须放在最后，才能把它之前所有修饰器
            // （包括 overlay 里的 BannerHost）都包进环境里。反过来写会让 BannerHost
            // 拿不到 Session，触发 SwiftUI 的 EnvironmentObject.error() -> SIGTRAP 闪退。
            RootView()
                .overlay(alignment: .top) { BannerHost() }
                .environmentObject(session)
        }
    }
#endif
}

#if STAGE_A || STAGE_B
struct StageProbe: View {
    let text: String

    var body: some View {
        VStack(spacing: 12) {
            Text(text)
                .font(.title3.bold())
            Text("这是诊断包，不是正式界面")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}
#endif

struct RootView: View {
    @EnvironmentObject private var session: Session

    var body: some View {
        Group {
            if session.isLoggedIn {
                TabView {
                    DevicesView()
                        .tabItem { Label("设备", systemImage: "drop.fill") }
                    MissionsView()
                        .tabItem { Label("积分", systemImage: "star.circle.fill") }
                    WalletView()
                        .tabItem { Label("账单", systemImage: "creditcard.fill") }
                    SettingsView()
                        .tabItem { Label("设置", systemImage: "gearshape.fill") }
                }
            } else {
                LoginView()
            }
        }
    }
}

/// 顶部轻提示，Session.banner 有值就显示 2.5 秒
struct BannerHost: View {
    @EnvironmentObject private var session: Session
    @State private var visible = false

    var body: some View {
        VStack(spacing: 0) {
            if let text = session.banner, visible {
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.black.opacity(0.82), in: Capsule())
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            Spacer(minLength: 0)
        }
        .animation(.easeInOut(duration: 0.2), value: visible)
        .onChange(of: session.banner) { _ in
            visible = true
            Task {
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                visible = false
                session.banner = nil
            }
        }
    }
}
