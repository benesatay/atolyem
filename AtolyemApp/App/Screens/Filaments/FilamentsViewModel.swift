import Foundation
import Combine
import AtolyemKit

@MainActor final class FilamentsViewModel: ScreenModel, FilamentEditor {
    @Published private(set) var rows: [FilamentRowViewModel] = []
    /// Silinmeden önce onay bekleyen filament.
    @Published private(set) var deletingFilament: Filament?
    /// Ajanın önerdiği, kullanıcı onaylayana dek yazılmayan üretici sıcaklık aralığı değişikliği (FS-07).
    @Published private(set) var proposal: LimitProposal?
    @Published private(set) var products: [FilamentProductGroup] = []
    @Published private(set) var selectedProductID = ""
    @Published private(set) var selectedColorID = ""
    private var inventoryUpdates: AnyCancellable?
    private let catalog: FilamentCatalog

    init(app: AppModel, coordinator: (any Coordinator<AppRoute>)? = nil, catalog: FilamentCatalog = .studio) {
        self.catalog = catalog
        super.init(app: app, coordinator: coordinator)
        inventoryUpdates = app.$filaments.removeDuplicates().sink { [weak self] in self?.show($0) }
    }

    var canImportFromStudio: Bool { !catalog.presets.isEmpty && !isBusy }

    /// Aktarma kapalıysa nedeni: Studio kurulu değil ya da kayıtlı kullanıcı profili yok.
    var importHelp: String {
        if catalog.names.isEmpty { return "Bambu Studio /Applications altında bulunamadı; profiller okunamıyor." }
        if catalog.presets.isEmpty { return "Bambu Studio'da kayıtlı kullanıcı filament profili yok." }
        return "Bambu Studio'daki kullanıcı profillerini ekler; listede olanları atlar."
    }

    struct LimitProposal: Identifiable, Equatable {
        let product: FilamentProduct
        let text: String
        var id: String { product.id }
    }

    /// Sıcaklık aralığı gönderimde makaranın denetim ölçüsüdür; ajanın isteği onaya sunulur, onaylanınca yazılır.
    // İş kuralı: docs/memory-bank/filament-settings.md (FS-07).
    func propose(_ product: FilamentProduct, replacing current: FilamentProduct) {
        func text(_ range: ClosedRange<Int>?) -> String { range.map { "\($0.lowerBound)–\($0.upperBound) °C" } ?? "yok" }
        proposal = LimitProposal(product: product, text: "\(product.brand) \(product.material)\nNozul: \(text(current.limits.nozzle)) → \(text(product.limits.nozzle))\nTabla: \(text(current.limits.bed)) → \(text(product.limits.bed))")
    }
    func cancelProposal() { proposal = nil }
    /// Onay düğmesine basılınca sistem önce sunumu kapatır ve `proposal` temizlenir; yazılacak ürün sunumdan gelir.
    func confirmProposal(_ proposal: LimitProposal) async {
        self.proposal = nil
        do { try await app.data.save([], product: proposal.product) } catch { return show(error: AppFailure.describe(error)) }
        show(app.filaments)
        showToast("Sıcaklık aralığı kaydedildi")
    }

    var deletingText: String? {
        deletingFilament.map { "\($0.brand) \($0.material)" + ($0.color.isEmpty ? "" : " · \($0.color)") }
    }

    func load() async { show(app.filaments) }

    private func show(_ filaments: [Filament]) {
        products = FilamentProductGroup.group(filaments)
        if !products.contains(where: { $0.id == selectedProductID }) { selectedProductID = products.first?.id ?? "" }
        if !colors.contains(where: { $0.id == selectedColorID }) { selectedColorID = colors.first?.id ?? "" }
        rows = filaments.map { filament in
            let row = bind(FilamentRowViewModel(filament: filament, catalog: catalog))
            row.onDelete = { [weak self] in self?.deletingFilament = $0 }
            return row
        }
    }

    var selectedProduct: FilamentProductGroup? { products.first { $0.id == selectedProductID } }
    var colors: [FilamentColorGroup] { selectedProduct?.colors ?? [] }
    var selectedColor: FilamentColorGroup? { colors.first { $0.id == selectedColorID } }
    var selectedRows: [FilamentRowViewModel] {
        let ids = Set(selectedColor?.spools.map(\.id) ?? [])
        return rows.filter { ids.contains($0.id) }
    }
    var profileSummary: String {
        guard let product = selectedProduct else { return "" }
        if product.hasMixedProfiles { return "Makaralarda farklı profiller kayıtlı" }
        return catalog.names[product.profile] ?? (product.profile.isEmpty ? "Profil seçilmedi" : product.profile)
    }
    private func selectSpool(_ spool: Filament) {
        guard let product = products.first(where: { $0.spools.contains { $0.id == spool.id } }) else { return }
        selectedProductID = product.id
        selectedColorID = colors.first { $0.spools.contains { $0.id == spool.id } }?.id ?? ""
    }
    func selectProduct(_ id: String) { selectedProductID = id; selectedColorID = colors.first?.id ?? "" }
    func selectColor(_ id: String) { selectedColorID = id }
    func addSelectedColor() {
        guard let template = selectedColor?.spools.first else { return add() }
        coordinator?.show(.sheet(.newSpool(template)))
    }
    var pendingChecks: [PrintJob] { app.pendingFilamentJobs }
    func check(_ job: PrintJob) { coordinator?.show(.sheet(.filamentCheck(job))) }
    func add() { coordinator?.show(.sheet(.filament(nil))) }

    // İş kuralı: docs/memory-bank/filament-products.md (FG-03).
    func add(brand: String, material: String, color: String, hex: String, profile: String, status: FilamentStatus = .available, label: String = "", colorStyle: FilamentColorStyle = .solid, limits: FilamentLimits = FilamentLimits(),
             remaining: Double? = Filament.netGrams, remainingApprox: Bool = false) async -> Bool {
        let spool = Filament(id: Filament.newID(), brand: brand, material: material, color: color, hex: hex, profile: profile, created: "",
                             status: status, label: label, colorStyle: colorStyle, limits: limits, remaining: remaining, remainingApprox: remainingApprox)
        guard await save([spool], limits: limits) else { return false }
        showToast("Filament eklendi")
        return true
    }

    func update(_ id: String, brand: String, material: String, color: String, hex: String, profile: String, status: FilamentStatus = .available, label: String = "", colorStyle: FilamentColorStyle = .solid, limits: FilamentLimits = FilamentLimits(),
                remaining: Double? = nil, remainingApprox: Bool = false) async -> Bool {
        let spool = Filament(id: id, brand: brand, material: material, color: color, hex: hex, profile: profile, created: "",
                             status: status, label: label, colorStyle: colorStyle, limits: limits, remaining: remaining, remainingApprox: remainingApprox)
        guard await save([spool], limits: limits) else { return false }
        showToast("Filament kaydedildi")
        return true
    }

    /// Makara ve ürün aralığı tek yazımla kayıtlara gider; kurallara uymayan değişiklik yazılmaz.
    private func save(_ spools: [Filament], limits: FilamentLimits? = nil) async -> Bool {
        let product = spools.first.flatMap { spool in limits.flatMap { FilamentProduct.changed(in: app.filamentProducts, brand: spool.brand, material: spool.material, limits: $0) } }
        do { try await app.data.save(spools, product: product) } catch { show(error: AppFailure.describe(error)); return false }
        show(app.filaments)
        if let spool = spools.first { selectSpool(spool) }
        return true
    }

    /// Studio kullanıcı profillerinden marka ve malzemesi listede olmayanları renksiz ekler; renk sonra düzenlenir.
    func importFromStudio() async {
        var existing = Set(app.filaments.map { "\($0.brand) \($0.material)".lowercased() })
        let added = catalog.presets.filter { existing.insert("\($0.brand) \($0.material)".lowercased()).inserted }.map {
            Filament(id: Filament.newID(), brand: $0.brand, material: $0.material, color: "", hex: "", profile: $0.profile, created: "", remaining: Filament.netGrams)
        }
        if !added.isEmpty, !(await save(added)) { return }
        showToast(added.isEmpty ? "Studio profillerinin hepsi zaten listede" : "Studio'dan \(added.count) filament eklendi", info: added.isEmpty)
    }

    func cancelDelete() { deletingFilament = nil }

    /// Sil düğmesine basılınca sistem önce sunumu kapatır ve `deletingFilament` temizlenir; silinecek makara sunumdan gelir.
    func confirmDelete(_ filament: Filament) async {
        deletingFilament = nil
        do { try await app.data.delete(filament.id) } catch { return show(error: AppFailure.describe(error)) }
        show(app.filaments)
        showToast("Filament silindi")
    }
}
