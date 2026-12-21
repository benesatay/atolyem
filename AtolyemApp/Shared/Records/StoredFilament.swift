import Foundation
import AtolyemKit

struct StoredFilament: StoredRecord {
    static let collection = "filaments"
    let id: String
    let brand: String
    let material: String
    let color: String
    let hex: String
    let profile: String
    var label: String? = nil
    var colorStyle: FilamentColorStyle? = nil
    let status: FilamentStatus?
    /// Kalan gram; alan eklenmeden önce yazılan makarada yoktur (FI-07).
    var remainingGrams: Double? = nil
    var remainingApprox: Bool? = nil

    init(id: String, brand: String, material: String, color: String, hex: String, profile: String, status: FilamentStatus? = .available) {
        self.id = id
        self.brand = brand
        self.material = material
        self.color = color
        self.hex = hex
        self.profile = profile
        self.status = status
    }

    init(_ filament: Filament) {
        self.init(id: filament.id, brand: filament.brand, material: filament.material, color: filament.color,
                  hex: filament.hex, profile: filament.profile, status: filament.status)
        label = filament.label; colorStyle = filament.color_style
        remainingGrams = filament.remaining; remainingApprox = filament.remainingApprox
    }

    init(_ draft: FilamentDraft) {
        self.init(id: draft.id, brand: draft.brand.trimmingCharacters(in: .whitespacesAndNewlines), material: draft.material.trimmingCharacters(in: .whitespacesAndNewlines),
                  color: draft.color.trimmingCharacters(in: .whitespacesAndNewlines), hex: draft.hex.uppercased(), profile: draft.profile, status: draft.status)
        label = draft.label.trimmingCharacters(in: .whitespacesAndNewlines); colorStyle = draft.colorStyle
        remainingGrams = draft.remaining; remainingApprox = draft.remainingApprox
    }

    var spool: Filament { spool(products: []) }

    /// Sıcaklık aralığı makaranın değil ürünündür (`FilamentProduct`).
    func spool(products: [FilamentProduct]) -> Filament {
        let product = FilamentProduct.id(brand: brand, material: material)
        return Filament(id: id, brand: brand, material: material, color: color, hex: hex, profile: profile, created: "", status: status ?? .available, label: label ?? "",
                        colorStyle: colorStyle ?? .solid, limits: products.first { $0.id == product }?.limits ?? FilamentLimits(),
                        remaining: remainingGrams, remainingApprox: remainingApprox ?? false)
    }

    var statusTitle: String { (status ?? .available).title }

    var name: String { [brand, material, color].filter { !$0.isEmpty }.joined(separator: " ") }
}
