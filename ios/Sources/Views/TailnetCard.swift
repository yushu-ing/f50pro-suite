import SwiftUI

struct TailnetCard: View {
    let store: F50Store
    var compact = false
    @Environment(\.scenePhase) private var phase
    @State private var expanded = false
    @State private var devicesOpen = false
    @State private var query = ""
    @State private var info: TailnetInfo?
    @State private var owner = ""
    @State private var errorText: String?
    @State private var busy = false
    @State private var testing = ""
    @State private var samples: [String: (TailnetInfo.Ping, Date)] = [:]
    @State private var change: Change?

    private struct Change: Identifiable {
        let id = UUID()
        let host: String
        let action: TailnetInfo.Action
        let description: String
    }

    private var connected: Bool { store.connectionState == .connected }
    private var visible: Bool { !compact || expanded }
    private var current: TailnetInfo? { connected && owner == store.routerHost ? info : nil }
    private var refreshID: String {
        "\(store.routerHost)|\(connected)|\(visible)|\(phase == .active)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if compact {
                Button { expanded.toggle() } label: {
                    HStack {
                        heading
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            .font(.caption.bold()).foregroundStyle(.secondary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            } else {
                heading
            }
            if visible {
                if !connected {
                    Button("连接 F50 Pro 后管理") { store.showConnectSheet = true }.nativeGlassButton()
                } else if let current {
                    controls(current)
                } else if errorText == nil {
                    ProgressView("正在读取组网信息…").font(.caption)
                }
                if let errorText {
                    Text(errorText).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if connected {
                    Button { send(.status) } label: {
                        Label("刷新状态", systemImage: "arrow.clockwise")
                            .font(.caption.weight(.semibold)).frame(maxWidth: .infinity)
                    }.nativeGlassButton().disabled(busy)
                }
            }
        }
        .padding(14)
        .liquidGlassRounded(22)
        .task(id: refreshID) {
            if !connected || owner != store.routerHost {
                owner = store.routerHost
                info = nil
                errorText = nil
                samples = [:]
                query = ""
                change = nil
                devicesOpen = false
            }
            guard visible, connected, phase == .active else { return }
            while !Task.isCancelled {
                if !busy { await request(.status, host: store.routerHost) }
                do { try await Task.sleep(for: .seconds(20)) } catch { return }
            }
        }
        .alert(item: $change) { item in
            Alert(title: Text("确认更改 Tailscale？"), message: Text(item.description),
                  primaryButton: .destructive(Text("确认")) { send(item.action, host: item.host) },
                  secondaryButton: .cancel(Text("取消")))
        }
    }

    private var heading: some View {
        HStack {
            Label("Tailscale", systemImage: "point.3.connected.trianglepath.dotted")
                .font(.subheadline.bold()).foregroundStyle(.primary)
            Spacer(minLength: 2)
            if let current, visible {
                Text(current.label).font(.caption.bold())
                    .foregroundStyle(current.online ? Color.green : Color.secondary)
            } else if compact {
                Text("远程管理").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func controls(_ r: TailnetInfo) -> some View {
        let remote = r.running && !TailnetInfo.isLocal(owner)
        VStack(spacing: 8) {
            Toggle("运行服务", isOn: Binding(get: { r.running }, set: { value in
                if value {
                    send(.service(true))
                } else if !remote {
                    change = Change(host: owner, action: .service(false),
                                    description: "远程连接将断开。设备登录和开机自启设置会保留。")
                }
            })).disabled(remote || busy)
            Toggle("开机自启", isOn: Binding(get: { r.autostart }, set: { send(.autostart($0)) }))
                .disabled(busy)
        }.font(.subheadline)
        if remote {
            Text("请通过局域网 IP 管理，才能关闭服务并避免远程失联。")
                .font(.caption).foregroundStyle(.secondary)
        }
        if r.state == "NeedsLogin" {
            Text("请在路由器上完成 Tailscale 登录。").font(.caption).foregroundStyle(.secondary)
        }
        if !r.ip.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(r.name).bold()
                    Spacer()
                    Text("v" + r.version).font(.caption).foregroundStyle(.secondary)
                }
                Text(r.ip).monospacedDigit()
                if !r.dns.isEmpty { Text(r.dns).font(.caption).foregroundStyle(.secondary) }
            }.font(.subheadline).textSelection(.enabled)
            HStack {
                copyButton("复制 IP", value: r.ip)
                copyButton("复制远程管理地址", value: "http://\(r.ip)/f50/")
            }
        }
        if r.running {
            HStack {
                Text("出口节点")
                Spacer()
                Menu {
                    Button("不使用出口节点") { confirmExit("", info: r) }
                    ForEach(r.exits) { peer in
                        Button("\(peer.name) · \(peer.ip)") { confirmExit(peer.ip, info: r) }
                    }
                } label: {
                    Text(r.exitName).lineLimit(2)
                }.disabled(busy || r.state != "Running" || (r.exits.isEmpty && r.exitIp.isEmpty))
            }.font(.subheadline)
            Divider()
            DisclosureGroup(isExpanded: $devicesOpen) {
                peers(r)
            } label: {
                Text("组网设备 · \(r.peers.filter(\.online).count) / \(r.peers.count) 在线")
                    .font(.subheadline.weight(.medium))
            }
        }
    }

    private func copyButton(_ label: String, value: String) -> some View {
        Button(label) {
            UIPasteboard.general.string = value
            store.showToast("已复制到剪贴板")
        }.font(.caption.weight(.medium)).nativeGlassButton()
    }

    private func confirmExit(_ ip: String, info: TailnetInfo) {
        guard ip != info.exitIp else { return }
        let detail = ip.isEmpty ? "恢复本地出口。" : "使用 \(ip) 作为出口。"
        change = Change(host: owner, action: .exitNode(ip),
                        description: detail + "这会改变 F50 的上网路径，连接可能短暂中断。")
    }

    private func peers(_ r: TailnetInfo) -> some View {
        let filtered = r.peers.filter {
            query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.ip.contains(query)
        }
        return VStack(spacing: 10) {
            TextField("搜索设备名或 IP", text: $query)
                .textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
            if filtered.isEmpty {
                Text("没有匹配的设备").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(filtered) { peer in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(peer.name).font(.subheadline.weight(.medium)).textSelection(.enabled)
                        Text([peer.ip, peer.os, peer.ip == r.exitIp ? "当前出口" : ""]
                            .filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                        Text(connection(peer)).font(.caption.monospacedDigit())
                            .foregroundStyle(peer.online ? Color.green : Color.secondary)
                    }
                    Spacer(minLength: 0)
                    Button(testing == peer.ip ? "测试中" : "Ping") { send(.ping(peer.ip)) }
                        .font(.caption.bold()).nativeGlassButton()
                        .disabled(busy || !r.online || !peer.online)
                        .accessibilityLabel("Ping \(peer.name)")
                }
                Divider()
            }
        }.padding(.top, 10)
    }

    private func connection(_ peer: TailnetInfo.Peer) -> String {
        guard peer.online else { return "离线" }
        if let (ping, date) = samples[peer.ip], date.timeIntervalSinceNow > -30 {
            return "在线 · \(ping.route.label) · \(ping.ms.formatted()) ms"
        }
        return "在线 · \(peer.route.label)"
    }

    private func send(_ action: TailnetInfo.Action, host: String? = nil) {
        let expected = host ?? owner
        Task { await request(action, host: expected) }
    }

    private func request(_ action: TailnetInfo.Action, host: String) async {
        guard connected, host == store.routerHost, !busy else { return }
        busy = true
        if case let .ping(ip) = action { testing = ip; samples[ip] = nil }
        defer { busy = false; testing = "" }
        do {
            let response = try await store.tailnet(action, host: host)
            guard connected, host == store.routerHost, !Task.isCancelled else { return }
            errorText = nil
            switch response {
            case let .info(report):
                info = report
                if !report.running { samples = [:] }
            case let .pong(sample):
                samples[sample.ip] = (sample, Date())
                store.showToast("\(sample.route.label) · \(sample.ms.formatted()) ms")
            }
        } catch {
            guard !Task.isCancelled, host == store.routerHost else { return }
            if case F50APIError.rpcFailure(let code, _) = error, [4, 6, -32001, -32002].contains(code) {
                info = nil
                errorText = "未安装 Tailscale 管理服务或当前账号无权限"
            } else {
                errorText = error.localizedDescription
            }
            if case .status = action { return }
            store.showToast(errorText ?? "操作失败", isError: true)
        }
    }
}
