import SwiftUI

struct UplinkSpeedCard: View {
    let store: F50Store
    @Environment(\.scenePhase) private var scenePhase
    @State private var expanded = false
    @State private var report: UplinkSpeed?
    @State private var errorText: String?
    @State private var mode = "quick"
    @State private var target = "auto"
    @State private var commandPending = false
    @State private var refresh = 0
    @State private var showConfirmation = false
    @State private var confirmedLink: UplinkSpeed.Link?
    @State private var confirmedHost = ""

    private var link: UplinkSpeed.Link? { report?.current }
    private var active: Bool { report?.running == true }
    private var connected: Bool { store.connectionState == .connected }
    private var routeHint: String {
        let snap = store.snapshot
        return [store.routerHost, String(connected), snap.routeMode.rawValue,
                snap.repeaterSSID, snap.repeaterIP, String(snap.repeaterConnected),
                String(snap.activeCard), String(scenePhase == .active)].joined(separator: "|")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { expanded.toggle() } label: {
                HStack(spacing: 8) {
                    Image(systemName: "speedometer").foregroundStyle(.blue)
                    Text(link?.title ?? "网络测速").font(.subheadline.bold())
                    Spacer(minLength: 0)
                    if !expanded {
                        Text(summary).font(.caption.monospacedDigit())
                            .foregroundStyle(active ? Color.blue : Color.secondary)
                    } else if let station = report?.station {
                        Text(station).font(.caption.bold()).foregroundStyle(.blue)
                            .lineLimit(1)
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(.blue.opacity(0.12), in: Capsule())
                    }
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.caption.bold()).foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, -12)
            .accessibilityValue(expanded ? "已展开" : "已收起")
            if expanded { details }
        }
        .padding(14)
        .liquidGlassRounded(22)
        .task(id: routeHint + "#\(refresh)") { await observe() }
        .alert("开始标准测速？", isPresented: $showConfirmation) {
            Button("取消", role: .cancel) {}
            Button("开始测速") {
                guard confirmedHost == store.routerHost, let key = confirmedLink?.key else { return }
                send(.start(mode: "standard", target: target, expected: key))
            }
        } message: {
            let via = confirmedLink?.isWiFi == true ? "Wi-Fi 中继" : "当前 SIM 卡"
            Text("将通过\(via)使用约 40 MB 流量。出口改变时自动停止。")
        }
    }

    private var summary: String {
        if active { return "测速中 \(min(100, max(0, report?.progress ?? 0)))%" }
        if report?.phase == "done" { return "查看结果" }
        return "展开测速"
    }

    @ViewBuilder
    private var details: some View {
        if !connected {
            Button("连接 F50 Pro 后测速") { store.showConnectSheet = true }
                .nativeGlassButton()
        } else if let report, let link = report.current {
            Text(link.description)
                .font(.caption).foregroundStyle(.secondary)
                .lineLimit(2).textSelection(.enabled)
            HStack(spacing: 6) {
                metric("下载", "arrow.down", .blue, report.download)
                metric("上传", "arrow.up", .green, report.upload)
                metric("延迟", "waveform.path.ecg", .purple, report.latency, latency: true)
            }
            if active {
                ProgressView(value: Double(report.progress ?? 0), total: 100)
            }
            controls
            Text(errorText ?? report.statusText)
                .font(.caption).monospacedDigit()
                .foregroundStyle(errorText != nil || report.phase == "error" ? Color.red : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else if let errorText {
            HStack {
                Text(errorText).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("重试") { refresh += 1 }.nativeGlassButton()
            }
        } else {
            HStack {
                ProgressView().controlSize(.small)
                Text("正在读取上网出口…").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 10) {
            HStack {
                Text("测速站").font(.subheadline)
                Spacer()
                Picker("测速站", selection: $target) {
                    Text(link?.isWiFi == true ? "自动 · 低延迟优先" : "自动 · 同运营商优先").tag("auto")
                    Text("中国电信").tag("ct")
                    Text("中国移动").tag("cm")
                    Text("中国联通").tag("cu")
                    Text("Cloudflare").tag("cf")
                }
                .labelsHidden().pickerStyle(.menu).disabled(active || commandPending)
            }
            Picker("预计测速流量", selection: $mode) {
                Text("快速 · 约 4 MB").tag("quick")
                Text("标准 · 约 40 MB").tag("standard")
            }
            .pickerStyle(.segmented).disabled(active || commandPending)
            Button {
                if active, let id = report?.id {
                    send(.stop(id))
                } else if let key = link?.key {
                    if mode == "standard" {
                        confirmedHost = store.routerHost
                        confirmedLink = link
                        showConfirmation = true
                    } else {
                        send(.start(mode: mode, target: target, expected: key))
                    }
                }
            } label: {
                Label(active ? "停止测速" : (report?.phase == "done" ? "重新测速" : "开始测速"),
                      systemImage: active ? "stop.fill" : "play.fill")
                    .font(.subheadline.bold()).frame(maxWidth: .infinity).padding(.vertical, 3)
            }
            .nativeGlassButton(prominent: true)
            .tint(active ? .red : .accentColor)
            .disabled(commandPending || (active ? report?.id == nil : link?.key == nil))
        }
    }

    private func metric(_ name: String, _ symbol: String, _ color: Color,
                        _ value: Double?, latency: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 3) {
                Image(systemName: symbol).foregroundStyle(color)
                Text(name + (latency ? " ms" : " Mbps")).foregroundStyle(.secondary)
            }
            .font(.caption2).lineLimit(1).minimumScaleFactor(0.65)
            Text(value.map { String(format: latency ? "%.1f" : "%.2f", $0) } ?? "—")
                .font(.system(.title3, design: .rounded, weight: .bold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private func display(_ response: UplinkSpeed) {
        report = response
        errorText = response.current == nil ? (response.message ?? "请更新路由器上的测速服务") : nil
        if response.running {
            if let preset = response.mode { mode = preset }
            if let selected = response.target { target = selected }
        }
    }

    private func send(_ action: UplinkSpeed.Action) {
        guard connected, !commandPending else { return }
        let host = store.routerHost
        commandPending = true
        Task {
            defer { commandPending = false; refresh += 1 }
            do {
                let reply = try await store.uplinkSpeed(action)
                guard connected, store.routerHost == host else { return }
                display(reply)
            } catch {
                errorText = "请求失败，正在重新读取测速状态"
            }
        }
    }

    // A view refresh, foreground transition or reconnect can only fetch status.
    private func observe() async {
        guard connected, scenePhase == .active else {
            report = nil
            return
        }
        while !Task.isCancelled {
            if !commandPending {
                do {
                    let response = try await store.uplinkSpeed(.status)
                    guard !Task.isCancelled else { return }
                    if !commandPending { display(response) }
                } catch F50APIError.rpcFailure(let code, _) where [4, 6, -32002, -32000, -32601].contains(code) {
                    guard !Task.isCancelled else { return }
                    report = nil
                    errorText = "未安装测速服务或当前账号无权限"
                    return
                } catch {
                    guard !Task.isCancelled else { return }
                    errorText = "暂时无法读取测速状态，请检查设备连接"
                }
            }
            do { try await Task.sleep(for: active ? .milliseconds(750) : .seconds(6)) }
            catch { return }
        }
    }
}
