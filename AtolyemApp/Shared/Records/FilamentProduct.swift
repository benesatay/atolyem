import Foundation
import AtolyemKit

/// Bir filament ürününün üretici verisi; tek kaynağı kayıt dosyasıdır, makaralar sıcaklık aralığını buradan alır.
// İş kuralı: docs/memory-bank/filament-settings.md (FS-03).
struct FilamentProduct: StoredRecord {
    static let collection = "filament_products"
    let id: String
    let brand: String
    let material: String
    var limits: FilamentLimits
    var drying: String? = nil
    var maxVolumetricSpeed: Double? = nil
    var maxSpeed: Int? = nil
    var sources: [String]? = nil
    var notes: String? = nil

    init(brand: String, material: String, limits: FilamentLimits) {
        id = Self.id(brand: brand, material: material)
        self.brand = brand.trimmingCharacters(in: .whitespacesAndNewlines)
        self.material = material.trimmingCharacters(in: .whitespacesAndNewlines)
        self.limits = limits
    }

    /// Makaralar ürüne marka ve malzemeyle, büyük/küçük harf ve boşluk farkı gözetmeden bağlanır.
    static func id(brand: String, material: String) -> String {
        "\(brand) \(material)".lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func limits(for spool: Filament, in products: [FilamentProduct]) -> FilamentLimits {
        let product = id(brand: spool.brand, material: spool.material)
        return products.first { $0.id == product }?.limits ?? FilamentLimits()
    }

    /// Formdaki aralık ürünün kaydından farklıysa yazılacak ürün; ürün yok ve aralık boşsa `nil`. Aralık ürünün bütün
    /// renklerinin ve makaralarının ortak verisidir; ürünün diğer alanları korunur.
    static func changed(in products: [FilamentProduct], brand: String, material: String, limits: FilamentLimits) -> FilamentProduct? {
        let id = id(brand: brand, material: material)
        if var existing = products.first(where: { $0.id == id }) {
            guard existing.limits != limits else { return nil }
            existing.limits = limits
            return existing
        }
        return limits.isEmpty ? nil : FilamentProduct(brand: brand, material: material, limits: limits)
    }
}
