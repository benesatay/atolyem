import Foundation
import Darwin
import AtolyemKit

/// Uygulama tarafı: soketi dinler, her bağlantının isteğini `handler`'a verir ve yanıtını yazar. Aynı anda en çok
/// `connectionLimit` bağlantı işlenir, fazlası hemen kapatılır; okuma ve yazma 10 sn'de zaman aşımına uğrar.
final class AgentSocketServer: @unchecked Sendable {
    static let connectionLimit = 8
    private let path: String
    private let slots = ConnectionSlots(limit: AgentSocketServer.connectionLimit)
    private let handler: @Sendable (Data) async -> Data
    private let queue = DispatchQueue(label: "local.atolyem.agent")
    private var source: DispatchSourceRead?

    init(path: String = AgentSocket.path, handler: @escaping @Sendable (Data) async -> Data) {
        self.path = path; self.handler = handler
    }

    func start() throws {
        guard source == nil else { return }
        let directory = (path as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        guard chmod(directory, 0o700) == 0 else { throw ArchiveError("Ajan klasörünün izni ayarlanamadı.") }
        try removeStale()
        let descriptor = try AgentSocket.open()
        let bound = try AgentSocket.withAddress(path) { bind(descriptor, $0, $1) }
        guard bound == 0, chmod(path, 0o600) == 0, listen(descriptor, 8) == 0 else {
            close(descriptor)
            throw ArchiveError("Ajan soketi açılamadı: " + String(cString: strerror(errno)))
        }
        let source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
        source.setEventHandler { [weak self] in self?.accept(descriptor) }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        self.source = source
    }

    func stop() {
        guard let source else { return }
        source.cancel()
        self.source = nil
        unlink(path)
    }

    /// Önceki oturumdan kalan soket silinir; yolda soket olmayan bir dosya varsa dokunulmaz.
    private func removeStale() throws {
        var info = stat()
        guard lstat(path, &info) == 0 else { return }
        guard info.st_mode & S_IFMT == S_IFSOCK else { throw ArchiveError("Ajan soketinin yolunda başka bir dosya var: " + path) }
        unlink(path)
    }

    private func accept(_ listener: Int32) {
        let client = Darwin.accept(listener, nil, nil)
        guard client >= 0 else { return }
        guard AgentPeer.verified(client), slots.take() else { close(client); return }
        var on: Int32 = 1, timeout = timeval(tv_sec: 10, tv_usec: 0)
        setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(client, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        let handler = handler, slots = slots
        Task.detached {
            defer { close(client); slots.release() }
            guard let request = await Self.blocking({ try? AgentSocket.readLine(client) }), AgentPeer.verified(client) else { return }
            let reply = await handler(request)
            await Self.blocking { try? AgentSocket.write(client, reply) }
        }
    }
}

extension AgentSocketServer {
    // Bloklayan soket çağrısı Swift'in sınırlı iş parçacığı havuzunu tutmasın diye GCD'de koşar; yavaş istemciler diğer görevleri durdurmaz.
    fileprivate static func blocking<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async { continuation.resume(returning: work()) }
        }
    }
}

// Açık bağlantı sayacı; kabul soketin kuyruğunda, bırakma bağlantının görevinde olduğu için kilitlidir.
private final class ConnectionSlots: @unchecked Sendable {
    private let limit: Int
    private let lock = NSLock()
    private var open = 0

    init(limit: Int) { self.limit = limit }

    func take() -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard open < limit else { return false }
        open += 1
        return true
    }

    func release() {
        lock.lock(); defer { lock.unlock() }
        open -= 1
    }
}
