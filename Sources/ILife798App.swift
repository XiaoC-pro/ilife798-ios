import SwiftUI

@main
struct ILife798App: App {
    @StateObject private var session = Session()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
                .overlay(alignment: .top) { BannerHost() }
        }
    }
}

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
