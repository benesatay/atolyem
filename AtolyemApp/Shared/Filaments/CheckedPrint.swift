import Foundation
import AtolyemKit

/// Filament kontrolünün sorduğu baskı; kullanıcı hangi baskıyı yanıtladığını bu bilgilerden tanır (FB-05).
struct CheckedPrint: Equatable {
    let title: String
    /// Sürüme bağlanmamış baskıda `nil`.
    let version: String?
    let plate: String
    let started: String
    /// Baskı bitmemişse `nil`.
    let ended: String?
    let outcome: String

    init(job: PrintJob, title: String, build: PrintBuild?) {
        self.title = title
        version = job.isLinked ? job.versionLabel : nil
        plate = job.build_plate.map { number in
            let name = build?.plate(number)?.name ?? ""
            return name.isEmpty ? "Tabla \(number)" : "Tabla \(number) · \(name)"
        } ?? "Tablası bilinmiyor"
        started = ArchiveDate.dateTime(job.started)
        ended = job.ended.map(ArchiveDate.dateTime)
        outcome = StateLabel.job(job.state).text
    }
}
