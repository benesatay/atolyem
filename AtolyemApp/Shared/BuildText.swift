import Foundation
import AtolyemKit

/// İşin ve denemelerinin iki uygulamada aynı okunan metinleri.
enum BuildText {
    static func summary(_ progress: BuildProgress) -> String {
        var parts = ["\(progress.done)/\(progress.total) tabla tamamlandı", "\(progress.attempts.count) deneme"]
        if !progress.unmatched.isEmpty { parts.append("\(progress.unmatched.count) baskının tablası bekleniyor") }
        return parts.joined(separator: " · ")
    }

    /// İşin beğenisi; değerlendirilmemiş işte tamamlanıp tamamlanmadığı.
    static func state(_ progress: BuildProgress) -> StateLabel {
        switch progress.build.isLiked {
        case true?: StateLabel(text: "Beğendim", tone: .positive)
        case false?: StateLabel(text: "Beğenmedim", tone: .warning)
        case nil: progress.isComplete ? StateLabel(text: "Tamamlandı", tone: .positive) : StateLabel(text: "Devam ediyor", tone: .active)
        }
    }

    /// Denemenin tablası, durumu ve bitiş zamanı.
    static func attempt(_ job: PrintJob, in build: PrintBuild) -> String {
        let plate = job.build_plate.flatMap(build.plate)?.title ?? "Tablası bilinmiyor"
        return [plate, StateLabel.job(job.state).text, ArchiveDate.text(job.ended ?? job.started)].joined(separator: " · ")
    }

    /// Denemesi olan ya da gönderimi süren işler; gönderimi düşen boş iş listelenmez.
    static func listed(_ builds: [PrintBuild], jobs: [PrintJob]) -> [BuildProgress] {
        builds.filter { build in jobs.contains { $0.build_id == build.id } }.map { BuildRules.progress($0, jobs: jobs) }
    }
}
