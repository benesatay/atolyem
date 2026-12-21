import Foundation
import Combine
import AtolyemKit

/// Genel bakışta süren baskının plakası ve ayrıntısı: G-code yazıcının bildirdiği katmana kadar çizilir; plakanın filamentleri,
/// gramı ve süre tahmini dilimlenmiş dosyadan okunur.
// İş kuralı: docs/memory-bank/plate-previews.md (Süren baskı).
@MainActor final class LivePrintCardViewModel: CardModel {
    typealias PlatePreviews = @Sendable (_ versionID: String) async throws -> [PlatePreview]

    struct Print: Equatable {
        let versionID: String
        /// Sürümdeki dilim plakası; bilinmiyorsa sürüm tek plakalıysa o plaka bulunur.
        let plate: Int?
    }

    struct Details: Equatable {
        let version: String
        let filaments: [RunningPrint.Line]
        let grams: String?
        let duration: String?
    }

    struct Inputs {
        var jobs: [PrintJob] = []
        var report = PrinterReport()
        var inventory: [Filament] = []
        var versions: [ArchiveVersion] = []
    }

    @Published private(set) var preview: ToolpathPreviewViewModel?
    @Published private(set) var plate: Int?
    @Published private(set) var details: Details?
    private let makePreview: (String) -> ToolpathPreviewViewModel
    private let platePreviews: PlatePreviews
    private var shown: Print?
    private var summary: PlatePreview?
    private var inputs = Inputs()
    private var layer = 0
    private var lookup: Task<Void, Never>?
    private var updates: AnyCancellable?

    init(makePreview: @escaping (String) -> ToolpathPreviewViewModel, platePreviews: @escaping PlatePreviews) {
        self.makePreview = makePreview
        self.platePreviews = platePreviews
        super.init(id: "live-print")
    }

    convenience init(app: AppModel) {
        self.init(makePreview: { ToolpathPreviewViewModel(versionID: $0, app: app) }) { id in
            try await app.archive { try ThreeMF.platePreviews($0.verifiedFile(id, sliced: true)) }
        }
        updates = Publishers.CombineLatest4(app.$jobs, app.$monitor.map(\.data), app.$filaments, app.$versions)
            .sink { [weak self] jobs, report, inventory, versions in
                self?.update(Inputs(jobs: jobs, report: report, inventory: inventory, versions: versions))
            }
    }

    deinit { lookup?.cancel() }

    var title: String {
        guard let plate else { return "Basılan plaka" }
        return "Basılan plaka · " + (summary?.title ?? "Plaka \(plate)")
    }

    /// Süren işin sürümü; plakası makaraların ayrıldığı plakadır.
    static func current(jobs: [PrintJob], report: PrinterReport) -> Print? {
        guard let job = RunningPrint.job(jobs: jobs, report: report), let versionID = job.version_id else { return nil }
        return Print(versionID: versionID, plate: job.filaments.first?.plate)
    }

    func update(_ next: Inputs, now: Date = Date()) {
        inputs = next
        let print = Self.current(jobs: next.jobs, report: next.report)
        if print != shown {
            shown = print
            start(print)
        }
        layer = next.report.layer_num.map(Int.init) ?? 0
        if layer > 0 { preview?.follow(layer: layer) }
        refreshDetails(now: now)
    }

    private func start(_ next: Print?) {
        lookup?.cancel()
        preview = nil
        plate = nil
        summary = nil
        guard let next else { return }
        if let number = next.plate { show(next.versionID, plate: number) }
        let read = platePreviews
        lookup = Task { [weak self] in
            guard let found = try? await read(next.versionID), !Task.isCancelled, let self, self.shown == next,
                  let number = next.plate ?? (found.count == 1 ? found[0].number : nil) else { return }
            self.summary = found.first { $0.number == number }
            if self.preview == nil { self.show(next.versionID, plate: number) }
            self.refreshDetails(now: Date())
        }
    }

    private func show(_ versionID: String, plate: Int) {
        let preview = makePreview(versionID)
        self.plate = plate
        self.preview = preview
        if layer > 0 { preview.follow(layer: layer) }
        preview.show(plate: plate)
    }

    private func refreshDetails(now: Date) {
        let job = plate == nil ? nil : RunningPrint.job(jobs: inputs.jobs, report: inputs.report)
        let next = job.map { job in
            Self.details(job: job, plate: summary, report: inputs.report, inventory: inputs.inventory,
                         recipe: inputs.versions.first { $0.id == job.version_id }?.recipe)
        }
        if next != details { details = next }
    }

    // MARK: - Ayrıntı

    /// Plaka özeti okunamadıysa sürüm ve işin makaraları gösterilir; dosyada olmayan değer uydurulmaz.
    static func details(job: PrintJob, plate: PlatePreview?, report: PrinterReport, inventory: [Filament], recipe: PreparationRecipe?) -> Details {
        guard let plate else {
            return Details(version: RunningPrint.versionName(job), filaments: RunningPrint.spools(job, inventory: inventory), grams: nil, duration: nil)
        }
        let filaments = plate.filaments.map { slot in
            let spool = spool(for: slot.slot, slotCount: plate.filaments.count, job: job, inventory: inventory, recipe: recipe)
            let parts = ["Yuva \(slot.slot)", slot.type, spool?.displayLabel ?? "", slot.grams.map(grams) ?? ""]
            let hex = slot.color.isEmpty ? spool.flatMap { $0.hex.isEmpty ? nil : $0.hex } : String(slot.color.dropFirst())
            return RunningPrint.Line(label: parts.filter { !$0.isEmpty }.joined(separator: " · "), hex: hex)
        }
        return Details(version: RunningPrint.versionName(job), filaments: filaments,
                       grams: plate.grams.map { gramsLine(total: $0, percent: report.mc_percent) },
                       duration: plate.seconds.map { "Tahmini süre " + JobState.remaining(Double($0) / 60) })
    }

    // İş kuralı: docs/memory-bank/plate-previews.md (Süren baskı).
    static func gramsLine(total: Double, percent: Double?) -> String {
        guard let percent else { return "Toplam " + grams(total) }
        let used = total * min(max(percent, 0), 100) / 100
        return "Toplam \(grams(total)) · ~\(grams(used)) harcandı · ~\(grams(total - used)) kaldı"
    }

    /// Hazırlık reçetesi yuvaya işin makaralarından birini atadıysa o; reçetesiz sürümde yalnız tek yuva ve tek makara eşlenir.
    static func spool(for slot: Int, slotCount: Int, job: PrintJob, inventory: [Filament], recipe: PreparationRecipe?) -> Filament? {
        let ids = job.filamentIDs
        let assigned = recipe?.assignments.first { $0.slot == slot }.map(\.filamentID).flatMap { ids.contains($0) ? $0 : nil }
        guard let id = assigned ?? (slotCount == 1 && ids.count == 1 ? ids[0] : nil) else { return nil }
        return inventory.first { $0.id == id }
    }

    private static func grams(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)).locale(Locale(identifier: "tr_TR"))) + " g"
    }
}
