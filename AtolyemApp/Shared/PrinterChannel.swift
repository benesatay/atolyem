import Foundation
import AtolyemKit

/// Yazıcıya dosya ve kapalı komut kümesinin gittiği yol. Uygulama testleri ağsız bir sahtesini verir.
protocol PrinterChannel: Sendable {
    func upload(_ file: URL, as name: String, progress: (@Sendable (UInt64) -> Void)?) async throws
    func download(_ candidates: [String], to file: URL, progress: (@Sendable (UInt64) -> Void)?) async throws -> String?
    func send(_ command: PrinterCommand) async throws
    /// Kamera karelerinin JPEG akışı; akış bitince bağlantı kapanır.
    func cameraFrames() throws -> AsyncThrowingStream<Data, Error>
}

extension PrinterChannel {
    func upload(_ file: URL, as name: String) async throws {
        try await upload(file, as: name, progress: nil)
    }

    func download(_ candidates: [String], to file: URL) async throws -> String? {
        try await download(candidates, to: file, progress: nil)
    }
}

/// Bağlı izleyicinin MQTT oturumu, `PrinterProtocolValues`'un verdiği FTPS istemcisi ve kamera.
/// Erişim kodu yalnız aktarım ya da kamera açılırken Anahtar Zinciri'nden okunur; kanal onu saklamaz.
struct LivePrinterChannel: PrinterChannel {
    let monitor: PrinterMonitor
    let makeFileTransfer: @Sendable () throws -> any PrinterFileTransfer
    let makeCamera: @Sendable () throws -> PrinterCamera

    func upload(_ file: URL, as name: String, progress: (@Sendable (UInt64) -> Void)?) async throws {
        try await makeFileTransfer().upload(file, as: name, progress: progress)
    }

    func download(_ candidates: [String], to file: URL, progress: (@Sendable (UInt64) -> Void)?) async throws -> String? {
        try await makeFileTransfer().download(candidates, to: file, progress: progress)
    }

    func send(_ command: PrinterCommand) async throws {
        try await monitor.send(command)
    }

    func cameraFrames() throws -> AsyncThrowingStream<Data, Error> {
        try makeCamera().frames()
    }
}
