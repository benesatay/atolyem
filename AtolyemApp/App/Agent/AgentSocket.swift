import Foundation
import Darwin
import AtolyemKit

/// Uygulama ile köprü arasındaki yerel kanal: Unix soketi, bağlantı başına tek satır istek ve tek satır yanıt.
/// Soket yalnız bu kullanıcının açabileceği bir klasördedir; bağlanan sürecin kullanıcısı ayrıca denetlenir.
enum AgentSocket {
    static var path: String {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Atolyem/agent.sock").path
    }
    static let maxMessage = 1 << 20

    /// Köprünün tek isteği; dilimleme dakikalar sürebildiği için yanıtta zaman aşımı yoktur.
    static func call(_ request: Data, path: String = AgentSocket.path) throws -> Data {
        let descriptor = try open()
        defer { close(descriptor) }
        let connected = try withAddress(path) { connect(descriptor, $0, $1) }
        guard connected == 0 else { throw ArchiveError("Atölyem açık değil ya da Ayarlar'da Ajan erişimi kapalı.") }
        guard AgentPeer.verified(descriptor) else { throw ArchiveError("Atölyem kimliği doğrulanamadı.") }
        try write(descriptor, request)
        return try readLine(descriptor)
    }

    static func open() throws -> Int32 {
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw ArchiveError("Ajan soketi açılamadı.") }
        var on: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        return descriptor
    }

    static func withAddress<T>(_ path: String, _ body: (UnsafePointer<sockaddr>, socklen_t) -> T) throws -> T {
        var address = sockaddr_un()
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { throw ArchiveError("Ajan soketinin yolu çok uzun.") }
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }

    /// İlk satır sonuna kadar okur; bağlantı başına tek mesaj olduğu için sonrası atılır.
    static func readLine(_ descriptor: Int32) throws -> Data {
        var data = Data(), buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = read(descriptor, &buffer, buffer.count)
            if count < 0, errno == EINTR { continue }
            guard count >= 0 else { throw ArchiveError("Ajan soketinden okunamadı.") }
            guard count > 0 else { return data }
            if let end = buffer[..<count].firstIndex(of: 10) {
                data.append(contentsOf: buffer[..<end])
                guard data.count <= maxMessage else { throw ArchiveError("Ajan mesajı çok büyük.") }
                return data
            }
            data.append(contentsOf: buffer[..<count])
            guard data.count <= maxMessage else { throw ArchiveError("Ajan mesajı çok büyük.") }
        }
    }

    static func write(_ descriptor: Int32, _ data: Data) throws {
        let bytes = [UInt8](data) + [10]
        var sent = 0
        while sent < bytes.count {
            let count = bytes[sent...].withUnsafeBytes { Darwin.write(descriptor, $0.baseAddress, $0.count) }
            if count < 0, errno == EINTR { continue }
            guard count > 0 else { throw ArchiveError("Ajan soketine yazılamadı.") }
            sent += count
        }
    }
}
