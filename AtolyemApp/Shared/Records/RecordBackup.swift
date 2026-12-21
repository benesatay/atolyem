import Foundation
import AtolyemKit

/// Kayıtların arşivdeki yedeği ve kayıt dosyasının biçimi; alan adı koleksiyon adıdır.
// İş kuralı: docs/memory-bank/filament-products.md (FG-06).
struct RecordBackup: Codable, Equatable {
    static let currentFormat = 1
    var format = Self.currentFormat
    var projects: [Project]
    var versions: [ArchiveVersion]
    var jobs: [PrintJob]
    var builds: [PrintBuild]
    var filaments: [StoredFilament]
    var filament_products: [FilamentProduct]
    var feedback: [CatalogFeedback]
    var recommendations: [CatalogRecommendation]
    var cleanups: [Cleanup]

    /// Kimliğe göre sıralı ve anahtarları sıralı yazılır; değişmeyen kayıtlar aynı baytları verir.
    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var sorted = self
        sorted.projects.sort { $0.id < $1.id }; sorted.versions.sort { $0.id < $1.id }; sorted.jobs.sort { $0.id < $1.id }
        sorted.builds.sort { $0.id < $1.id }; sorted.filaments.sort { $0.id < $1.id }; sorted.filament_products.sort { $0.id < $1.id }
        sorted.feedback.sort { $0.id < $1.id }; sorted.recommendations.sort { $0.id < $1.id }; sorted.cleanups.sort { $0.id < $1.id }
        return try encoder.encode(sorted) + Data("\n".utf8)
    }
}
