import Foundation
import AtolyemKit

/// Ajana dönen alanlar yalnız bu tiplerdir; erişim kodu, IP, seri, `device_key`, özet ve dosya yolu taşımazlar.
/// `AgentCommandsTests` alan listesini sabitler.
enum AgentResult {
    struct Status: Encodable {
        let connection: String
        let state: String?
        let progress: Int?
        let remainingMinutes: Int?
        let layer: Int?
        let totalLayers: Int?
        let task: String?
        let hasError: Bool
        let sendBlocker: String?
        let printDialog: PrintDialog?
        let recentJobs: [Job]
    }

    struct PrintDialog: Encodable {
        let version: String
        let plate: Int
        let phase: String
        let failure: String?
    }

    struct Job: Encodable {
        let id: String
        let title: String
        let state: String
        let started: String
        let ended: String?
        let version: String?
        let verdict: String?
        let detailsPending: Bool?
    }

    struct PrintHistory: Encodable {
        let attempts: [Attempt]
        let nextOffset: Int?
    }

    struct Attempt: Encodable {
        struct Spool: Encodable {
            let id: String
            let brand: String?
            let material: String?
            let color: String?
            let profile: String?
        }

        let job: String
        let project: String?
        let version: String?
        let state: String
        let ended: String?
        let plate: Int?
        let jobVerdict: String?
        let buildVerdict: String?
        let filaments: [Spool]
        let lesson: PrintLesson?
        let issue: String?
        let detailsPending: Bool
    }

    struct Project: Encodable {
        let id: String
        let name: String
    }

    struct Version: Encodable {
        let id: String
        let project: String
        let label: String
        let created: String
        let final: Bool
        /// Kaynak bağlantısı; yoksa `nil`.
        let source: String?
        let recipe: Recipe?

        init(_ version: ArchiveVersion) {
            id = version.id; project = version.project; label = version.label; created = version.created
            final = version.isFinal
            source = version.source.isEmpty ? nil : version.source
            recipe = version.recipe.map(Recipe.init)
        }
    }

    /// Sürümün hazırlık reçetesi; Baskı hazırla formunun gösterdiği alanlar.
    struct Recipe: Encodable {
        struct Assignment: Encodable { let slot: Int; let filament: String; let profile: String }
        let link: String?
        let profileID: String?
        let plate: Int?
        let assignments: [Assignment]
        let settingsChanged: Bool
        let overrides: StudioOverrides?

        init(_ recipe: PreparationRecipe) {
            link = recipe.source.isEmpty ? nil : recipe.source
            profileID = recipe.profileID.isEmpty ? nil : recipe.profileID
            plate = recipe.plate
            assignments = recipe.assignments.map { Assignment(slot: $0.slot, filament: $0.filamentID, profile: $0.profileName) }
            settingsChanged = recipe.settings != nil
            overrides = recipe.overrides
        }
    }

    struct Filament: Encodable {
        let id: String
        let label: String
        let brand: String
        let material: String
        let color: String
        let status: String
        let profile: String
        /// Ürünün üretici verisi (°C, mm³/s); kayıtlarda yoksa `nil`.
        let nozzle: [Int]?
        let bed: [Int]?
        let drying: String?
        let maxVolumetricSpeed: Double?
        let sources: [String]?

        init(_ filament: AtolyemKit.Filament, products: [FilamentProduct]) {
            id = filament.id; label = filament.displayLabel; brand = filament.brand; material = filament.material
            color = filament.color; status = filament.status.rawValue; profile = filament.profile
            let product = products.first { $0.id == FilamentProduct.id(brand: filament.brand, material: filament.material) }
            nozzle = filament.limits.nozzle.map { [$0.lowerBound, $0.upperBound] }; bed = filament.limits.bed.map { [$0.lowerBound, $0.upperBound] }
            drying = product?.drying; maxVolumetricSpeed = product?.maxVolumetricSpeed; sources = product?.sources
        }
    }

    struct Inspection: Encodable {
        let file: String
        let title: String
        let plates: [SourcePlate]
        let slots: [Slot]
        let settings: Settings
        let objects: [SourceObject]
        /// İndirilenler'de aynı modeli taşıyan, seçilmeyen daha eski dosyalar; boş değilse seçim kullanıcıya söylenir.
        let otherDownloads: [String]
        /// Kaynakta katmana eklenmiş duraklatma ve renk değişimlerinin yükseklikleri (mm); dilimlenen dosyada bulunmayabileceği kullanıcıya söylenir.
        let layerStops: [Double]
    }

    struct SourceObject: Encodable {
        let id: Int
        let name: String
        let plates: [Int]
        let settings: [String: String]

        init(_ object: AtolyemKit.SourceObject) {
            id = object.id; name = object.name; plates = object.plates; settings = object.settings
        }
    }

    struct SourcePlate: Encodable {
        let number: Int
        let name: String
    }

    struct Slot: Encodable {
        let slot: Int
        let material: String
        let options: [SlotOption]
    }

    struct SlotOption: Encodable {
        let filament: String
        let label: String
        let profiles: [String]
    }

    struct Settings: Encodable {
        let layerHeight: Double
        let wallLoops: Int
        let infillPercent: Int
        let support: Bool
        let brim: String
        let seamSlope: String
        let avoidCrossingWalls: Bool

        init(_ settings: SliceSettings) {
            layerHeight = settings.layerHeight; wallLoops = settings.wallLoops; infillPercent = settings.infillPercent
            support = settings.support; brim = settings.brim.rawValue
            seamSlope = settings.seamSlope.rawValue; avoidCrossingWalls = settings.avoidCrossingWalls
        }
    }

    struct Prepared: Encodable {
        let version: Version?
        let plates: [Plate]
        /// Dosyanın makaralara göre uyarıları; engeller hazırlığı durdurur.
        let filamentWarnings: [String]
        var dryRun: Bool?
        var supportInterface: [SupportInterfaceMeasurement]?
    }

    struct Imported: Encodable {
        let version: Version
        let filamentWarnings: [String]
    }

    struct Plate: Encodable {
        let number: Int
        let name: String
        let minutes: Int?
        let grams: Double?
        let layerHeight: Double?
        let nozzleTemperatures: [NozzleTemperature]
        let bedType: String?
        let bedTemperature: Int?
        /// `printer_model_id`; A1 için `N2S`.
        let printerModel: String?

        init(_ plate: SlicedPlateSummary) {
            number = plate.number; name = plate.name; minutes = plate.seconds.map { $0 / 60 }; grams = plate.grams; layerHeight = plate.layerHeight
            nozzleTemperatures = plate.nozzleTemperatures.sorted { $0.key < $1.key }.map { NozzleTemperature(slot: $0.key, celsius: $0.value) }
            bedType = plate.bedType; bedTemperature = plate.bedTemperature; printerModel = plate.printerModel
        }
    }

    struct NozzleTemperature: Encodable {
        let slot: Int
        let celsius: Int
    }

    /// `preview_plates`'in plakası; görüntü yanıtın görsel içeriğindedir, `image` onun sırasıdır (yanıta sığmadıysa `nil`).
    struct PlatePreview: Encodable {
        let number: Int
        let name: String
        let minutes: Int?
        let grams: Double?
        let filaments: [PlateFilament]
        let image: Int?
    }

    struct PlateFilament: Encodable {
        let slot: Int
        let type: String
        let color: String
        let grams: Double?
    }

    /// `preview_toolpath`'in özeti; görüntü yanıtın görsel içeriğindedir.
    struct ToolpathPreview: Encodable {
        let plate: Int
        let layer: Int
        let layers: Int
        /// Çizilen en üst katmanın yüksekliği (mm).
        let height: Float
        let segments: Int
        /// Yolda bulunan türler, önizlemedeki adlarıyla.
        let features: [String]
    }

    struct Notice: Encodable {
        let message: String
    }

    /// Aralık değişikliği onaya sunulduysa `notice` bunu söyler.
    struct AddedFilament: Encodable {
        let filament: Filament
        let notice: String?
    }

    /// `cleanup`'ın sonucu: silinen kayıtların kimlikleri.
    struct Cleanup: Encodable {
        let id: String
        let versions: [String]
        let projects: [String]
        let message: String
    }
}
