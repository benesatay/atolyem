import Foundation
@testable import AtolyemKit
@testable import Atolyem

/// Ağsız kanal: yüklemeleri, indirme isteklerini ve komutları kaydeder; istenirse hata verir.
/// `downloadSource` verilirse ilk aday bulunmuş sayılır ve o dosya hedefe kopyalanır.
final class FakeChannel: PrinterChannel, @unchecked Sendable {
    private let lock = NSLock()
    private var uploadLog: [(path: String, name: String)] = []
    private var downloadLog: [[String]] = []
    private var commandLog: [PrinterCommand] = []
    var onUpload: (@Sendable () async -> Void)?
    var uploadError: Error?
    /// Yükleme sırasında ilerleme olarak bildirilecek bayt sayıları.
    var uploadProgress: [UInt64] = []
    var sendError: Error?
    var downloadSource: String?
    /// Kamera her açıldığında çağrılır; verilmezse hiç kare gelmeyen ve bitmeyen akış döner.
    var onCamera: (@Sendable () throws -> AsyncThrowingStream<Data, Error>)?
    private var cameraCount = 0

    var uploads: [(path: String, name: String)] { lock.withLock { uploadLog } }
    var downloads: [[String]] { lock.withLock { downloadLog } }
    var commands: [PrinterCommand] { lock.withLock { commandLog } }
    var cameraOpens: Int { lock.withLock { cameraCount } }

    func upload(_ file: URL, as name: String, progress: (@Sendable (UInt64) -> Void)?) async throws {
        if let uploadError { throw uploadError }
        lock.withLock { uploadLog.append((file.path, name)) }
        for bytes in uploadProgress { progress?(bytes) }
        if let onUpload { await onUpload() }
    }

    func download(_ candidates: [String], to file: URL, progress: (@Sendable (UInt64) -> Void)?) async throws -> String? {
        lock.withLock { downloadLog.append(candidates) }
        guard let first = candidates.first else { return nil }
        let uploaded = lock.withLock { uploadLog.last(where: { "/" + $0.name == first })?.path }
        guard let downloadSource = downloadSource ?? uploaded else { return nil }
        try FileManager.default.copyItem(atPath: downloadSource, toPath: file.path)
        return first
    }

    func send(_ command: PrinterCommand) async throws {
        if let sendError { throw sendError }
        lock.withLock { commandLog.append(command) }
    }

    func cameraFrames() throws -> AsyncThrowingStream<Data, Error> {
        lock.withLock { cameraCount += 1 }
        if let onCamera { return try onCamera() }
        return AsyncThrowingStream { _ in }
    }
}
