import Foundation
import AtolyemKit

struct FilamentCheckDraft: Identifiable, Equatable {
    let id: String
    let name: String
    var color: String
    var empty: Bool?
    // İş kuralı: docs/memory-bank/filament-feedback.md (FB-04).
    var isComplete: Bool { empty != nil && !color.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var check: FilamentCheck { FilamentCheck(filamentID: id, empty: empty ?? false, color: color) }
    init(_ filament: Filament) {
        id = filament.id; name = "\(filament.brand) \(filament.material) · \(filament.displayLabel)"; color = filament.color
    }
    init(_ filament: StoredFilament) {
        id = filament.id; name = "\(filament.brand) \(filament.material) · \(filament.spool.displayLabel)"; color = filament.color
    }
}
