import SwiftUI

struct MissionsView: View {
    @EnvironmentObject private var session: Session

    var body: some View {
        NavigationStack {
            List {
                if !session.hasPoints {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("积分通道未登录").font(.headline)
                            Text("积分走 ApplicationType 1,5，需要单独用短信码登录一次；任务提交还要签名盐（设置里填）。设备启停不依赖这里面任何东西。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                } else {
                    Section {
                        HStack {
                            VStack(alignment: .leading) {
                                Text("可用积分").font(.caption).foregroundStyle(.secondary)
                                Text("\(session.pointsValid)").font(.largeTitle.bold())
                            }
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text("累计").font(.caption).foregroundStyle(.secondary)
                                Text("\(session.pointsTotal)").font(.title3.monospacedDigit())
                            }
                        }
                    }

                    Section("任务") {
                        ForEach(session.missions) { mission in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(mission.name).font(.subheadline)
                                    Text("+\(mission.score) 积分 · \(mission.done)/\(mission.limit)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button(mission.finished ? "已完成" : (mission.isSignIn ? "签到" : "执行")) {
                                    Task { await session.run(mission) }
                                }
                                .buttonStyle(.bordered)
                                .disabled(mission.finished || session.busy)
                            }
                        }
                        if session.missions.isEmpty {
                            Text("暂无任务可做").font(.footnote).foregroundStyle(.secondary)
                        }
                    }

                    Section {
                        Button {
                            Task { await session.refreshMissions() }
                        } label: {
                            Label("刷新任务", systemImage: "arrow.clockwise")
                        }
                    }
                }
            }
            .navigationTitle("积分")
            .refreshable { await session.refreshMissions() }
            .task { if session.hasPoints { await session.refreshMissions() } }
        }
    }
}
