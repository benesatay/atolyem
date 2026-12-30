import Foundation
import AtolyemKit
import simd

@MainActor final class VersionInspectionViewModel: CardModel {
    enum Mode: String, CaseIterable {
        case model = "Model", layers = "Katmanlar", comparison = "Karşılaştır"
    }

    struct Geometry {
        let scene: ModelPlateScene
        let area: Double

        init?(_ source: ModelPlateScene) {
            guard let first = source.parts.first?.vertices.first else { return nil }
            var low = first, high = first, area = 0.0
            for part in source.parts {
                for vertex in part.vertices {
                    low = simd_min(low, vertex)
                    high = simd_max(high, vertex)
                }
                for i in stride(from: 0, to: part.indices.count, by: 3) {
                    if i % 16384 == 0 && Task.isCancelled { return nil }
                    let a = part.vertices[Int(part.indices[i])]
                    let b = part.vertices[Int(part.indices[i + 1])]
                    let c = part.vertices[Int(part.indices[i + 2])]
                    area += Double(simd_length(simd_cross(b - a, c - a))) / 2
                }
            }
            self.area = area
            // Küçük bir parça tüm tabla ölçeğinde görünmez kalır. Kamerayı yalnız ağın sınırlarına oturt.
            let colors = source.colors.map { color in
                let lift = max(0, 0.30 - max(color.x, color.y, color.z))
                return color + SIMD4<Float>(lift, lift, lift, 0)
            }
            scene = ModelPlateScene(id: source.id, plate: source.plate, bed: .zero, parts: source.parts,
                                    colors: colors, minimum: low, maximum: high, modelSize: source.modelSize)
        }

        var comparisonDimensions: [String]? {
            guard let size = scene.modelSize else { return nil }
            return [size.x, size.y, size.z].map { Self.decimal(Double($0)) }
        }

        var mesh: String {
            "\(scene.parts.count) parça · \(scene.triangleCount.formatted()) üçgen · \(Self.decimal(area)) mm² yüzey"
        }

        func underside() async -> ModelPlateScene {
            let sum = scene.minimum + scene.maximum
            let parts = scene.parts.map { part in
                let vertices = part.vertices.map { SIMD3($0.x, sum.y - $0.y, sum.z - $0.z) }
                return ModelScene.Part(name: part.name, slot: part.slot, vertices: vertices, indices: part.indices, isModelVolume: part.isModelVolume)
            }
            return ModelPlateScene(id: -scene.id, plate: scene.plate, bed: .zero, parts: parts, colors: scene.colors,
                                   minimum: scene.minimum, maximum: scene.maximum, modelSize: scene.modelSize)
        }

        private static func decimal(_ number: Double) -> String {
            number.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "tr_TR")))
        }
    }

    struct File {
        let previews: [PlatePreview]
        let summaries: [SlicedPlateSummary]
        let geometry: [Int: Geometry]
        let issue: String?

        var plates: [Int] { Set(previews.map(\.number)).union(geometry.keys).sorted() }
    }

    struct Material: Identifiable {
        let id: Int
        let name: String
        let hex: String?
    }

    struct HistoryKey: Equatable {
        let jobs: [PrintJob]
        let revision: Int
    }

    struct Attempt: Identifiable {
        let id: String
        let title: String
        let summary: String?
        let lesson: PrintLesson?

        var filament: String {
            [lesson?.brand, lesson?.material, lesson?.color].compactMap { $0 }.joined(separator: " · ")
        }

        var calibration: String? {
            guard let value = lesson?.calibration else { return nil }
            return [value.printer, value.profile, "\(value.nozzleDiameter) mm nozul",
                    value.flowRatio.map { "Akış oranı \($0)" }, value.k.map { "K \($0)" },
                    value.maxVolumetricSpeed.map { "En yüksek akış \($0) mm³/sn" }]
                .compactMap { $0 }.joined(separator: " · ")
        }
    }

    struct Details {
        let version: ArchiveVersion
        let number: Int?
        let file: File
        let inventory: [Filament]

        var preview: PlatePreview? { file.previews.first { $0.number == number } }
        var geometry: Geometry? { number.flatMap { file.geometry[$0] } }
        var weight: String { preview?.grams.map(Self.grams) ?? "Bilinmiyor" }
        var time: String { preview?.seconds.map(Self.duration) ?? "Bilinmiyor" }

        var materials: [Material] {
            let assignments = version.recipe?.assignments ?? []
            let slots = preview?.filaments ?? []
            let ids = slots.isEmpty ? assignments.map(\.slot) : slots.map(\.slot)
            return ids.map { id in
                let slot = slots.first { $0.slot == id }
                let assignment = assignments.first { $0.slot == id }
                let spool = inventory.first { $0.id == assignment?.filamentID }
                let type = spool.map { [$0.brand, $0.material, $0.color].filter { !$0.isEmpty }.joined(separator: " ") }
                    ?? assignment?.profileName ?? slot?.type ?? ""
                let grams = ids.count > 1 ? slot?.grams.map(Self.grams) : nil
                let name = [type.isEmpty ? "Yuva \(id)" : type, grams].compactMap { $0 }.joined(separator: " · ")
                let color = slot?.color.isEmpty == false ? slot.map { String($0.color.dropFirst()) } : spool?.hex
                return Material(id: id, name: name, hex: color)
            }
        }

        var settings: String {
            guard let summary = file.summaries.first(where: { $0.number == number }) else { return "" }
            let machine = summary.printerModel.map { $0 == "N2S" ? "Bambu Lab A1" : $0 }
            let height = summary.layerHeight.map { $0.formatted(.number.locale(Locale(identifier: "tr_TR"))) + " mm katman" }
            let nozzle = Set(summary.nozzleTemperatures.values).sorted().map(String.init).joined(separator: "/")
            let bed = summary.bedTemperature.map { "Tabla \($0) °C" }
            return [machine, height, nozzle.isEmpty ? nil : "Nozul \(nozzle) °C", bed, summary.bedType]
                .compactMap { $0 }.joined(separator: " · ")
        }

        func changes(from other: Details) -> [String] {
            var result: [String] = []
            if let weight = preview?.grams, let previous = other.preview?.grams {
                let delta = ((weight - previous) * 100).rounded() / 100
                result.append("Tüketim " + (delta > 0 ? "+" : "") + Self.grams(delta == 0 ? 0 : delta))
            }
            if let time = preview?.seconds, let previous = other.preview?.seconds {
                let sign = time == previous ? "" : time > previous ? "+" : "−"
                result.append("Süre " + sign + Self.duration(abs(time - previous)))
            }
            if let now = geometry, let before = other.geometry {
                if let currentSize = now.comparisonDimensions, let previousSize = before.comparisonDimensions {
                    result.append(currentSize == previousSize ? "Dış ölçüler aynı (0,01 mm)" : "Dış ölçüler farklı")
                }
                let delta = ((now.area - before.area) * 100).rounded() / 100
                let area = delta.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "tr_TR")))
                if delta != 0 { result.append("Yüzey " + (delta > 0 ? "+" : "") + area + " mm²") }
            }
            return result
        }

        private static func grams(_ value: Double) -> String {
            value.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "tr_TR"))) + " g"
        }

        private static func duration(_ seconds: Int) -> String {
            let values = [(seconds / 3600, "sa"), (seconds / 60 % 60, "dk"), (seconds % 60, "sn")]
            return seconds == 0 ? "0 sn" : values.filter { $0.0 != 0 }.map { "\($0.0) \($0.1)" }.joined(separator: " ")
        }
    }

    let version: ArchiveVersion
    let layers: ToolpathPreviewViewModel
    @Published private(set) var mode = Mode.model
    @Published private(set) var selectedPlate: Int?
    @Published private(set) var referencePlate: Int?
    @Published private(set) var choices: [ArchiveVersion] = []
    @Published private(set) var referenceID: String?
    @Published private(set) var lower = false
    @Published private(set) var underside: ModelPlateScene?
    @Published private var file: File?
    @Published private var referenceFile: File?
    @Published private var printDetails: [String: AppModel.PrintDetail] = [:]
    @Published private var historyRevision = 0
    private let app: AppModel

    init(row: VersionRowViewModel, siblings: [VersionRowViewModel]) {
        app = row.app
        version = row.version
        layers = ToolpathPreviewViewModel(version: row.version, app: row.app)
        super.init(id: row.id)
        update(siblings.map(\.version))
    }

    var current: Details? {
        file.map { Details(version: version, number: selectedPlate, file: $0, inventory: app.filaments) }
    }
    var reference: Details? {
        guard let other = choices.first(where: { $0.id == referenceID }), let referenceFile else { return nil }
        return Details(version: other, number: referencePlate, file: referenceFile, inventory: app.filaments)
    }
    var displayedScene: ModelPlateScene? { lower ? underside : current?.geometry?.scene }
    var canShowLayers: Bool { current?.preview != nil }
    var comparisonKey: String? { mode == .comparison ? referenceID : nil }

    private var historyJobs: [PrintJob] { app.printHistory(version: version.id) }
    var historyKey: HistoryKey { HistoryKey(jobs: historyJobs, revision: historyRevision) }
    func refreshHistory() { historyRevision += 1 }

    // İş kuralı: docs/memory-bank/print-builds.md (PB-11), kit reposunda.
    var attempts: [Attempt] {
        historyJobs.compactMap { job in
            guard let detail = printDetails[job.id] else { return nil }
            let plate = job.sentPlate ?? detail.lesson?.plate
            if let plate, let selectedPlate, plate != selectedPlate { return nil }
            let date = ArchiveDate.dateTime(job.ended ?? job.started)
            let location = plate.map { "Plaka \($0)" } ?? "Plaka bilinmiyor"
            let title = [date, location, StateLabel.job(job.state).text].joined(separator: " · ")
            return Attempt(id: job.id, title: title, summary: detail.pending ? "Ayrıntı henüz kaydedilmedi." : detail.issue,
                           lesson: detail.lesson)
        }
    }

    func loadHistory() async {
        let details = await app.printDetails(for: historyJobs)
        guard !Task.isCancelled else { return }
        printDetails = details
    }

    func update(_ siblings: [ArchiveVersion]) {
        let versions = siblings.filter { $0.project == version.project }
        choices = versions.filter { $0.id != version.id }
        if !choices.contains(where: { $0.id == referenceID }) {
            let next = versions.firstIndex { $0.id == version.id }.map { $0 + 1 }
            selectReference(next.flatMap { versions.dropFirst($0).first?.id } ?? choices.first?.id)
        }
    }

    func selectReference(_ id: String?) {
        referenceID = id
        referenceFile = nil
        referencePlate = nil
    }

    func selectReferencePlate(_ number: Int) { referencePlate = number }

    func selectPlate(_ number: Int) {
        selectedPlate = number
        lower = false
        underside = nil
        if mode == .layers {
            if canShowLayers { layers.show(plate: number) } else { mode = .model }
        }
    }

    func selectMode(_ mode: Mode) {
        self.mode = mode
        if mode == .layers, let selectedPlate, canShowLayers { layers.show(plate: selectedPlate) }
    }

    func showLower(_ value: Bool) { lower = value }

    func loadUnderside() async {
        guard lower, underside == nil, let geometry = current?.geometry else { return }
        let flipped = await geometry.underside()
        guard !Task.isCancelled, selectedPlate == flipped.plate else { return }
        underside = flipped
    }

    func load() async {
        guard file == nil else { return }
        let loaded = await Self.read(id: id, app: app)
        guard !Task.isCancelled else { return }
        file = loaded
        if let plate = loaded.previews.first?.number ?? loaded.plates.first { selectPlate(plate) }
    }

    func loadReference() async {
        guard let key = comparisonKey, referenceFile == nil else { return }
        let loaded = await Self.read(id: key, app: app)
        guard !Task.isCancelled, key == comparisonKey else { return }
        referenceFile = loaded
        referencePlate = selectedPlate.flatMap { loaded.plates.contains($0) ? $0 : nil } ?? loaded.plates.first
    }

    private nonisolated static func read(id: String, app: AppModel) async -> File {
        async let model = ModelPreviewViewModel.scene(id: id, app: app)
        var previews: [PlatePreview] = [], summaries: [SlicedPlateSummary] = []
        var geometry: [Int: Geometry] = [:], issue: String?
        do {
            (previews, summaries) = try await app.archive { archive in
                let path = try archive.verifiedFile(id, sliced: true)
                return (try ThreeMF.platePreviews(path), (try? ThreeMF.plateSummaries(path)) ?? [])
            }
        } catch { issue = ArchiveError.describe(error) }
        do {
            let scene = try await model
            if !Task.isCancelled {
                geometry = ModelPlateScene.plates(scene, id: 1).compactMapValues(Geometry.init)
            }
        } catch { issue = issue ?? ArchiveError.describe(error) }
        return File(previews: previews, summaries: summaries, geometry: geometry, issue: issue)
    }
}
