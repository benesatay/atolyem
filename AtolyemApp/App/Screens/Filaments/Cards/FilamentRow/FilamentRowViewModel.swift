import Foundation
import AtolyemKit

@MainActor final class FilamentRowViewModel: CardModel {
    let filament: Filament
    /// Silme onayı ekranda sorulur.
    var onDelete: ((Filament) -> Void)?
    private let catalog: FilamentCatalog

    init(filament: Filament, catalog: FilamentCatalog) {
        self.filament = filament
        self.catalog = catalog
        super.init(id: filament.id)
    }

    var title: String { filament.displayLabel }
    var hex: String { filament.hex }
    var hasColor: Bool { !filament.hex.isEmpty }

    var detail: String {
        [filament.color.isEmpty ? "Renk girilmedi" : filament.color, profileName, filament.status.title, filament.remainingTitle].compactMap { $0 }.joined(separator: " · ")
    }

    /// Studio'da bulunmayan profil kimliğiyle gösterilir.
    private var profileName: String? {
        filament.profile.isEmpty ? nil : catalog.names[filament.profile] ?? filament.profile
    }

    func edit() { onNavigate?(.sheet(.filament(filament))) }
    func delete() { onDelete?(filament) }
}
