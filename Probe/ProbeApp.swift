import SwiftUI

// 探针 App：只有一行文字，其余工程设置与正式包完全一致（同一个 bundle id、同一份
// Info.plist 结构、同样由 CI 产出未签名 IPA）。
//
// 用途：用同一个自签工具签它。
//   - 探针能正常打开 -> 签名工具、bundle id、plist 结构这条链路没问题，闪退出在正式包的代码/资源里；
//   - 探针也闪退   -> 问题在「工具 + 这个 bundle id + 这份 plist」这一层，与 SwiftUI 代码无关。
@main
struct ProbeApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing: 12) {
                Text("探针正常")
                    .font(.largeTitle.bold())
                Text("如果看到这行字，说明签名和启动链路没问题")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
