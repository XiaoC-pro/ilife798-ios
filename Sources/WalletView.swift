import SwiftUI

struct WalletView: View {
    @EnvironmentObject private var session: Session

    var body: some View {
        NavigationStack {
            List {
                if let wallet = session.wallet {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(wallet.name).font(.caption).foregroundStyle(.secondary)
                            Text(String(format: "%.2f", wallet.total))
                                .font(.system(size: 40, weight: .bold, design: .rounded))
                            HStack(spacing: 16) {
                                Label(String(format: "余额 %.2f", wallet.cash), systemImage: "yensign.circle")
                                Label(String(format: "赠送 %.2f", wallet.gift), systemImage: "gift")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("账单") {
                    if session.bills.isEmpty {
                        Text("没有账单记录").font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(session.bills) { bill in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(bill.msg).font(.subheadline)
                                Text(dateText(bill.time)).font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text((bill.dir == 1 ? "-" : "+") + String(format: "%.2f", bill.payment))
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(bill.dir == 1 ? Color.primary : Color.green)
                        }
                        .padding(.vertical, 2)
                    }
                }

                Section {
                    Button {
                        Task {
                            await session.refreshWallet()
                            await session.refreshBills()
                        }
                    } label: {
                        Label("刷新钱包与账单", systemImage: "arrow.clockwise")
                    }
                    Text("只读展示：充值/退款要支付宝 SDK 与官方授权回调，这个侧载包不碰资金链路。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("钱包")
            .refreshable {
                await session.refreshWallet()
                await session.refreshBills()
            }
            .task {
                await session.refreshWallet()
                await session.refreshBills()
            }
        }
    }

    private func dateText(_ seconds: TimeInterval) -> String {
        guard seconds > 0 else { return "—" }
        let date = Date(timeIntervalSince1970: seconds > 1_000_000_000 ? seconds : seconds / 1000)
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: date)
    }
}
