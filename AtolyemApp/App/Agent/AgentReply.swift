import Foundation

/// Bir aracın sonucu; metin JSON'dur ya da kullanıcıya okunacak hata cümlesi. `images` MCP'ye görsel içerik olarak gider.
struct AgentReply: Codable, Equatable {
    struct Image: Codable, Equatable {
        /// Base64.
        var data: String
        var mimeType: String
    }

    var text: String
    var isError = false
    var images: [Image]?

    static func failure(_ text: String) -> AgentReply { AgentReply(text: text, isError: true) }

    /// Alanları sıralı JSON metni.
    static func json<T: Encodable>(_ value: T) throws -> AgentReply {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return AgentReply(text: String(decoding: try encoder.encode(value), as: UTF8.self))
    }
}
