import Foundation
import AtolyemKit

/// Bir işin tablaları ve denemeleri. Beğeni bir kez sorulur, kanıtlanamayan tabla bir kez eşlenir, tabla bu işte yeniden basılır.
// İş kuralı: docs/memory-bank/print-builds.md (PB-01, PB-03, PB-04, PB-05), kit reposunda.
@MainActor final class BuildViewModel: ScreenModel {
    let buildID: String
    private let control: PrintControlModel

    init(buildID: String, app: AppModel, control: PrintControlModel) {
        self.buildID = buildID
        self.control = control
        super.init(app: app)
        forward(control.objectWillChange)
    }

    var progress: BuildProgress? { app.builds.first { $0.id == buildID }.map { BuildRules.progress($0, jobs: app.jobs) } }
    var title: String { progress.map { app.projectName($0.build.project) } ?? "İş" }
    var summary: String { progress.map(BuildText.summary) ?? "İş bulunamadı; liste yenilendikten sonra yeniden dene." }
    var plates: [PlateProgress] { progress?.plates ?? [] }
    var unmatched: [PrintJob] { progress?.unmatched ?? [] }
    var asksReview: Bool { progress?.awaitsReview == true }
    var canReview: Bool { !isBusy && progress?.isComplete == true }

    /// Son biten deneme; ekranın başında gösterilir.
    var latest: String? {
        guard let progress, let job = progress.latestEnded else { return nil }
        return "Son baskı: " + BuildText.attempt(job, in: progress.build)
    }

    var verdict: String? {
        progress?.build.isLiked.map { $0 ? "Beğendin" : "Beğenmedin" }
    }

    func attempt(_ job: PrintJob) -> String {
        guard let build = progress?.build else { return "" }
        return [BuildText.attempt(job, in: build), job.isLinked ? job.versionLabel : nil].compactMap { $0 }.joined(separator: " · ")
    }

    /// Aynı modelin sürümlerinden ilk MakerWorld bağlantısı.
    var sourceURL: URL? {
        guard let build = progress?.build else { return nil }
        let source = app.versions.first { $0.project == build.project && !$0.source.isEmpty && (build.design.isEmpty || $0.design == build.design) }?.source
        return source.flatMap(ExternalLinks.makerWorldModel)
    }

    func openSource() { if let sourceURL { open(sourceURL) } }

    var reprintBlocker: String? { control.sendBlocker }

    /// Tablanın bu makinede dosyası olan en son basıldığı sürüm; yoksa tabla buradan yeniden basılamaz.
    func reprintVersion(_ plate: PlateProgress) -> ArchiveVersion? {
        plate.attempts.reversed().lazy.compactMap { job in self.app.versions.first { $0.id == job.version_id } }.first
    }

    /// Tabla, en son basıldığı sürümle bu işte yeniden basılır; onayda iş sorulmaz.
    func reprint(_ plate: PlateProgress) async {
        guard let version = reprintVersion(plate) else { return }
        let slicePlate = plate.attempts.last { $0.version_id == version.id }?.filaments.first?.plate
        await control.requestSend(version, reprint: .init(buildID: buildID, plateTitle: plate.plate.title, slicePlate: slicePlate))
    }

    func assign(_ job: PrintJob, plate: Int) async {
        do { try await app.data.assign(jobID: job.id, plate: plate) } catch {
            show(error: "Tabla kaydedilemedi: " + AppFailure.describe(error))
        }
    }

    // İş kuralı: docs/memory-bank/filament-feedback.md (FB-01).
    func review(liked: Bool) async -> Bool {
        do { try await app.data.review(buildID: buildID, liked: liked) } catch {
            show(error: "Değerlendirme kaydedilemedi: " + AppFailure.describe(error))
            return false
        }
        showToast("Değerlendirme kaydedildi")
        return true
    }
}
