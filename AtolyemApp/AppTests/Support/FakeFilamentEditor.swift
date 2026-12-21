import Foundation
import AtolyemKit
@testable import Atolyem

/// Filament formunun kayıtlarını `"add|update [id] marka malzeme hex"` olarak tutar.
@MainActor final class FakeFilamentEditor: FilamentEditor {
    private(set) var saves: [String] = []
    var result = true

    func add(brand: String, material: String, color: String, hex: String, profile: String, status: FilamentStatus, label: String, colorStyle: FilamentColorStyle, limits: FilamentLimits, remaining: Double?, remainingApprox: Bool) async -> Bool {
        saves.append("add \(brand) \(material) \(hex)")
        return result
    }

    func update(_ id: String, brand: String, material: String, color: String, hex: String, profile: String, status: FilamentStatus, label: String, colorStyle: FilamentColorStyle, limits: FilamentLimits, remaining: Double?, remainingApprox: Bool) async -> Bool {
        saves.append("update \(id) \(brand) \(material) \(hex)")
        return result
    }
}
