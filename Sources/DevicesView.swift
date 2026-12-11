import SwiftUI

struct DevicesView: View {
    @EnvironmentObject private var session: Session
    @State private var scanning = false

    var body: some View {
        NavigationStack {
            List {
                if session.devices.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("还没有设备").font(.headline)
                            Text("点左上角「扫码」扫设备上的二维码，或到 App 官方端把设备收藏进来后再刷新。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                    }
                }

                Section("设备") {
                    ForEach(session.devices) { device in
                        DeviceRow(device: device)
                    }
                }

                Section {
                    Button {
                        Task {
                            await session.refreshDevices()
                            await session.refreshAllStatus()
                        }
                    } label: {
                        Label("刷新设备与运行状态", systemImage: "arrow.clockwise")
                    }
                    Text("「开始洗浴」= GET /dev/start（带 ptype=91、cnt=1 的新版参数）；「结束洗浴」= GET /dev/end。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("我的设备")
            .refreshable {
                await session.refreshDevices()
                await session.refreshAllStatus()
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        scanning = true
                    } label: {
                        Label("扫码", systemImage: "qrcode.viewfinder")
                    }
                }
            }
            .sheet(isPresented: $scanning) {
                ScannerView { code in
                    Task { session.banner = await session.addByQRCode(code) }
                }
                .ignoresSafeArea()
            }
            .task {
                if session.devices.isEmpty { await session.refreshDevices() }
            }
        }
    }
}

private struct DeviceRow: View {
    @EnvironmentObject private var session: Session
    let device: Device

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: device.isRunning ? "drop.fill" : "drop")
                    .foregroundStyle(device.isRunning ? .blue : .secondary)
                Text(device.name).font(.headline)
                Spacer()
                Text(device.isRunning ? "运行中" : "空闲")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        (device.isRunning ? Color.blue : Color.gray).opacity(0.16),
                        in: Capsule()
                    )
                    .foregroundStyle(device.isRunning ? Color.blue : Color.secondary)
            }

            Text("设备号 \(device.id) · 状态 \(device.status) · 运行码 \(device.geneStatus)")
                .font(.caption2)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button {
                    Task { await session.start(device) }
                } label: {
                    Label("开始洗浴", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(session.busy)

                Button {
                    Task { await session.stop(device) }
                } label: {
                    Label("结束洗浴", systemImage: "stop.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.red)
                .disabled(session.busy)
            }
            .font(.subheadline)
        }
        .padding(.vertical, 6)
    }
}
