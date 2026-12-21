import Foundation
import AtolyemKit

/// Filament formunun kaydettiği yer; kayıt başarılıysa `true`, form ancak o zaman kapanır.
@MainActor protocol FilamentEditor: AnyObject {
    func add(brand: String, material: String, color: String, hex: String, profile: String, status: FilamentStatus, label: String, colorStyle: FilamentColorStyle, limits: FilamentLimits, remaining: Double?, remainingApprox: Bool) async -> Bool
    func update(_ id: String, brand: String, material: String, color: String, hex: String, profile: String, status: FilamentStatus, label: String, colorStyle: FilamentColorStyle, limits: FilamentLimits, remaining: Double?, remainingApprox: Bool) async -> Bool
}
