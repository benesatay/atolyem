import Foundation
import AtolyemKit

/// Süren baskının kaydından okunanlar: hangi iş, sürümün adı ve işin makaraları.
// İş kuralı: docs/memory-bank/plate-previews.md (Süren baskı).
enum RunningPrint {
    struct Line: Equatable, Hashable {
        let label: String
        /// `RRGGBB`; renk bilinmiyorsa `nil`.
        let hex: String?
    }

    static let printingStates: Set<String> = ["RUNNING", "PAUSE"]

    /// Yazıcı basıyorsa sürüme bağlı, en son başlamış süren iş.
    static func job(jobs: [PrintJob], report: PrinterReport) -> PrintJob? {
        guard printingStates.contains(report.gcode_state ?? "") else { return nil }
        return jobs.filter { $0.isLinked && JobState.stoppable.contains($0.state) }.max { $0.started < $1.started }
    }

    static func versionName(_ job: PrintJob) -> String {
        [job.project ?? "", job.versionLabel].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// İşe ayrılmış makaralar, stokta bulunanlar.
    static func spools(_ job: PrintJob, inventory: [Filament]) -> [Line] {
        job.filamentIDs.compactMap { id in inventory.first { $0.id == id } }.map {
            Line(label: [$0.material, $0.displayLabel].filter { !$0.isEmpty }.joined(separator: " · "), hex: $0.hex.isEmpty ? nil : $0.hex)
        }
    }
}
