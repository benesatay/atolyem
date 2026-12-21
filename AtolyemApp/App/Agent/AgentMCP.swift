import Foundation

/// Köprünün konuştuğu MCP (JSON-RPC 2.0) mesajları. Tanışma ve araç listesi burada yanıtlanır; yalnız
/// `tools/call` uygulamaya gider.
enum AgentMCP {
    static let protocolVersion = "2025-06-18"

    /// Bildirimlerin (kimliksiz mesaj) yanıtı yoktur; `nil` döner.
    static func respond(to message: [String: Any], call: (String, [String: Any]) -> AgentReply) -> [String: Any]? {
        guard let id = message["id"] else { return nil }
        let params = message["params"] as? [String: Any] ?? [:]
        switch message["method"] as? String {
        case "initialize":
            return result(id, ["protocolVersion": params["protocolVersion"] as? String ?? protocolVersion,
                               "capabilities": ["tools": ["listChanged": true]],
                               "serverInfo": ["name": "atolyem", "version": AppInfo.version]])
        case "ping":
            return result(id, [:])
        case "tools/list":
            return result(id, ["tools": AgentTools.definitions])
        case "tools/call":
            guard let name = params["name"] as? String else { return error(id, -32602, "Araç adı eksik.") }
            guard params["arguments"] == nil || params["arguments"] is [String: Any] else { return error(id, -32602, "Geçersiz parametreler.") }
            let reply = call(name, params["arguments"] as? [String: Any] ?? [:])
            let images = (reply.images ?? []).map { ["type": "image", "data": $0.data, "mimeType": $0.mimeType] }
            return result(id, ["content": [["type": "text", "text": reply.text]] + images, "isError": reply.isError])
        default:
            return error(id, -32601, "Desteklenmeyen yöntem.")
        }
    }

    private static func result(_ id: Any, _ result: [String: Any]) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "result": result]
    }

    static func error(_ id: Any, _ code: Int, _ message: String) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message] as [String: Any]]
    }
}
