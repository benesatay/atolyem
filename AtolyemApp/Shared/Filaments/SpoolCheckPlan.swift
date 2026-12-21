import AtolyemKit

/// Baskı sonrası kontrolde sorulacak makara: bağlı makara, yoksa yazıcının bildirdiğine uyan adaylar.
// İş kuralı: kit docs/memory-bank/filament-inventory.md (FI-05).
struct SpoolCheckPlan: Equatable {
    let assigned: [Filament]
    let candidates: [Filament]
    /// Adaylar yazıcının bildirdiği profilden geldi.
    let matchesReport: Bool

    init(reported: PrinterSpool?, assigned: [Filament], inventory: [Filament]) {
        self.assigned = assigned
        let matched = assigned.isEmpty ? reported?.candidates(in: inventory) ?? [] : []
        matchesReport = !matched.isEmpty
        candidates = assigned.isEmpty && matched.isEmpty ? inventory.filter { $0.status == .available } : matched
    }

    /// Tek aday yazıcının bildirdiğine uyuyorsa sorulmadan seçilir.
    var preselected: Filament? { matchesReport && candidates.count == 1 ? candidates[0] : nil }
    var needsChoice: Bool { assigned.isEmpty && preselected == nil }

    /// Bağlı makaralar ya da seçilen aday; seçim yoksa boş.
    func drafts(choosing id: String) -> [FilamentCheckDraft] {
        if !assigned.isEmpty { return assigned.map(FilamentCheckDraft.init) }
        return (preselected.map { [$0] } ?? candidates.filter { $0.id == id }).map(FilamentCheckDraft.init)
    }
}
