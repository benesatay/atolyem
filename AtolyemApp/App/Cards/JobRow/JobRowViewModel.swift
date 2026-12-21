import Foundation
import AtolyemKit

/// Baskı denemesi satırı; işe bağlanmamış biten baskıda "Beğendin mi?" sorusunu açar.
@MainActor final class JobRowViewModel: CardModel {
    let job: PrintJob
    let title: String
    /// İşe bağlı denemenin tablası.
    let plate: String?

    init(job: PrintJob, title: String, plate: String? = nil) {
        self.job = job
        self.title = title
        self.plate = plate
        super.init(id: job.id)
    }

    var awaitsReview: Bool { job.awaitsReview }
    var stateText: String { StateLabel.job(job.state).text }
    var note: String? { job.note.flatMap { $0.isEmpty ? nil : $0 } }

    var subtitle: String {
        var parts = [ArchiveDate.text(job.started)]
        if let plate { parts.append(plate) }
        if job.isLinked { parts.append(job.versionLabel) }
        return parts.joined(separator: " · ")
    }

    /// Sonuç girilmişse sonuç, girilmemişse işin durumu.
    var badge: StateLabel { job.outcome.map(StateLabel.verdict) ?? StateLabel.job(job.state) }

    func review() { onNavigate?(.sheet(.review(job))) }
}
