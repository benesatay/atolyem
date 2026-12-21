import Foundation
import Darwin
import AtolyemKit

// İptal bilgisi kilit altında; Process nesnesini yalnız çalışan iş parçacığı kullanır.
final class StudioProcessRun: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    func cancel() { lock.lock(); defer { lock.unlock() }; cancelled = true }
    private var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }

    func run(_ process: Process, timeout: TimeInterval) throws {
        guard !isCancelled else { throw CancellationError() }
        try process.run()
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && !isCancelled && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            let stopDeadline = Date().addingTimeInterval(1)
            while process.isRunning && Date() < stopDeadline { Thread.sleep(forTimeInterval: 0.02) }
            if process.isRunning { Darwin.kill(process.processIdentifier, SIGKILL) }
            process.waitUntilExit()
            if isCancelled { throw CancellationError() }
            throw ArchiveError("Dilimleme zaman aşımına uğradı.")
        }
        process.waitUntilExit()
        guard !isCancelled else { throw CancellationError() }
        guard process.terminationReason == .exit, process.terminationStatus == 0 else {
            throw ArchiveError("Dilimleme tamamlanamadı. Profilin A1 0.4 mm uyumunu kontrol edin.")
        }
    }
}
