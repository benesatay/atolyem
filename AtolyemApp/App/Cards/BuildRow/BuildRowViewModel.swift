import Foundation
import AtolyemKit

/// İş satırı: kaç tablanın basıldığı ve beğeni bekleyip beklemediği; dokununca iş ekranını açar.
@MainActor final class BuildRowViewModel: CardModel {
    let progress: BuildProgress
    let title: String

    init(progress: BuildProgress, title: String) {
        self.progress = progress
        self.title = title
        super.init(id: progress.id)
    }

    var awaitsReview: Bool { progress.awaitsReview }
    var subtitle: String { BuildText.summary(progress) }

    var badge: StateLabel { BuildText.state(progress) }

    func open() { onNavigate?(.sheet(.build(progress.id))) }
}
