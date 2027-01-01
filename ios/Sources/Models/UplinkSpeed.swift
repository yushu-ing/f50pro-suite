import Foundation

/// Values are reported by the router. The phone does not run any transfers.
struct UplinkSpeed: Decodable, Sendable {
    struct Link: Decodable, Sendable {
        let kind: String
        let key: String?
        let ssid: String?
        let band: String?
        var isWiFi: Bool { kind == "wifi" }
        var title: String {
            switch kind {
            case "wifi": return "Wi-Fi 中继测速"
            case "cell": return "蜂窝网络测速"
            default: return "网络测速"
            }
        }
        var description: String {
            switch kind {
            case "wifi": return [ssid, band].compactMap { $0 }.joined(separator: " · ")
            case "cell": return "使用当前 SIM 卡流量"
            default: return "等待上网出口"
            }
        }
    }

    enum Action: Sendable {
        case status
        case start(mode: String, target: String, expected: String)
        case stop(String)

        var request: (method: String, params: [String: String]) {
            switch self {
            case .status: return ("status", [:])
            case let .start(mode, target, expected):
                return ("start", ["mode": mode, "target": target, "expected": expected])
            case let .stop(id): return ("stop", ["id": id])
            }
        }
    }

    let current: Link?
    let id: String?
    let phase: String
    let running: Bool
    let mode, target, station, message, carrier, band: String?
    let download, upload, latency, finished, trafficMb: Double?
    let progress: Int?

    static func decode(_ data: Data) throws -> UplinkSpeed {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Self.self, from: data)
    }

    var statusText: String {
        let stage: String
        switch phase {
        case "starting": stage = "准备测速"
        case "selecting": stage = "正在选择测速站"
        case "latency": stage = "检测 TCP 延迟"
        case "download": stage = "正在下载"
        case "upload": stage = "正在上传"
        case "cancelled": stage = "已停止"
        case "done":
            if let finished {
                let when = Date(timeIntervalSince1970: finished)
                let time = when.formatted(date: Calendar.current.isDateInToday(when) ? .omitted : .abbreviated, time: .shortened)
                stage = time + " 测速完成"
            } else {
                stage = "测速完成"
            }
        default: stage = message ?? "由 F50 测速，出口改变时自动停止"
        }
        let traffic = trafficMb.map { String(format: "接口流量约 %.1f MB", $0) }
        let details: [String?] = [stage, current?.isWiFi == true ? nil : carrier,
                                  current?.isWiFi == true ? nil : band, traffic]
        return details.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
