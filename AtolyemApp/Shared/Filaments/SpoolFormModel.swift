import Foundation
import Combine
import AtolyemKit

@MainActor final class SpoolFormModel: ObservableObject, Identifiable {
    let id = UUID()
    @Published var draft: FilamentDraft
    @Published private(set) var products: [FilamentProductGroup]
    @Published private(set) var productID = ""
    @Published private(set) var colorID = ""

    init(draft: FilamentDraft, products: [FilamentProductGroup] = []) {
        self.draft = draft; self.products = products
        updateProducts(products)
    }
    var product: FilamentProductGroup? { products.first { $0.id == productID } }
    var colors: [FilamentColorGroup] { product?.colors ?? [] }
    var isEditing: Bool { !draft.id.isEmpty }
    var statuses: [FilamentStatus] { FilamentStatus.allCases.filter { $0 != .pending || draft.status == .pending } }
    var canSave: Bool { draft.isValid }
    var profileOptions: [String] { Array(Set(product?.spools.map(\.profile) ?? [])).filter { !$0.isEmpty }.sorted() }

    /// Elle girilen kalan tartıya dayanır; yaklaşık işareti kalkar (FI-07).
    func setRemaining(_ grams: Double?) {
        draft.remaining = grams; draft.remainingApprox = false
    }

    func updateProducts(_ products: [FilamentProductGroup]) {
        self.products = products
        productID = products.first { $0.brand.caseInsensitiveCompare(draft.brand) == .orderedSame && $0.material.caseInsensitiveCompare(draft.material) == .orderedSame }?.id ?? ""
        colorID = colors.first { $0.name.caseInsensitiveCompare(draft.color) == .orderedSame && $0.style == draft.colorStyle }?.id ?? ""
    }
    // İş kuralı: docs/memory-bank/filament-products.md (FG-02), docs/memory-bank/filament-settings.md (FS-03).
    func selectProduct(_ id: String) {
        productID = id; colorID = ""
        if let product {
            draft.brand = product.brand; draft.material = product.material
            if !product.hasMixedProfiles { draft.profile = product.profile }
            else if !product.spools.contains(where: { $0.profile == draft.profile }) { draft.profile = "" }
            draft.limits = product.spools.first { !$0.limits.isEmpty }?.limits ?? FilamentLimits()
        } else { draft.brand = ""; draft.material = ""; draft.profile = ""; draft.limits = FilamentLimits() }
        draft.color = ""; draft.hex = ""; draft.colorStyle = .solid
    }
    func selectColor(_ id: String) {
        colorID = id
        if let color = colors.first(where: { $0.id == id }) {
            draft.color = color.spools.first?.color ?? ""; draft.hex = color.hex; draft.colorStyle = color.style
        } else { draft.color = ""; draft.hex = ""; draft.colorStyle = .solid }
    }
}
