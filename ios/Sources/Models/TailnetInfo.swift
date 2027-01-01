import Foundation

struct TailnetInfo: Decodable, Sendable {
    enum Route: String, Decodable {
        case direct, derp, peer, idle, unknown

        var label: String {
            switch self {
            case .direct: return "直连"
            case .derp: return "DERP 中继"
            case .peer: return "设备中继"
            case .idle: return "空闲"
            case .unknown: return "已响应"
            }
        }
    }

    struct Peer: Decodable, Identifiable {
        let name, ip, os: String
        let online, eligible: Bool
        let route: Route
        var id: String { ip }
    }

    struct Ping: Decodable, Sendable {
        let ip: String
        let route: Route
        let ms: Double
    }

    enum Action: Sendable {
        case status, service(Bool), autostart(Bool), ping(String), exitNode(String)

        var request: (method: String, params: [String: Any]) {
            switch self {
            case .status: return ("status", [:])
            case let .service(value): return ("service", ["enabled": value])
            case let .autostart(value): return ("autostart", ["enabled": value])
            case let .ping(ip): return ("ping", ["ip": ip])
            case let .exitNode(ip): return ("exit_node", ["ip": ip])
            }
        }
    }

    enum Response: Sendable {
        case info(TailnetInfo)
        case pong(Ping)

        static func decode(_ data: Data, for action: Action) throws -> Response {
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            if case .ping = action {
                return .pong(try decoder.decode(Ping.self, from: data))
            }
            return .info(try decoder.decode(TailnetInfo.self, from: data))
        }
    }

    let running, online, autostart: Bool
    let ip, name, dns, state, version, exitIp: String
    let peers: [Peer]

    var label: String {
        if !running { return "已停止" }
        if online { return "在线" }
        switch state {
        case "NeedsLogin": return "待登录"
        case "NeedsMachineAuth": return "待批准"
        case "Starting": return "连接中"
        case "Stopped": return "未连接"
        case "Unavailable": return "状态未知"
        default: return "离线"
        }
    }

    var exits: [Peer] { peers.filter { $0.online && $0.eligible } }
    var exitName: String {
        if exitIp.isEmpty { return exits.isEmpty ? "暂无可用出口节点" : "不使用出口节点" }
        return exits.first { $0.ip == exitIp }?.name ?? "\(exitIp)（不可用）"
    }

    static func isLocal(_ host: String) -> Bool {
        let address = host.replacingOccurrences(of: "https://", with: "")
            .replacingOccurrences(of: "http://", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let parts = (address.split(separator: ":").first ?? "").split(separator: ".")
        let ip = parts.compactMap { UInt8($0) }
        guard parts.count == 4, ip.count == 4 else { return false }
        return ip[0] == 10 || (ip[0] == 192 && ip[1] == 168) ||
            (ip[0] == 172 && (16...31).contains(ip[1]))
    }
}
