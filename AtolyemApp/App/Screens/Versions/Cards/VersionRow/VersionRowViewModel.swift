import Foundation
import CoreGraphics
import AtolyemKit

@MainActor final class VersionRowViewModel: CardModel {
    @Published private(set) var verification: String?
    @Published private(set) var preview: CGImage?
    @Published private(set) var cover: URL?
    private var didLoad = false
    private let readPreview: (() async -> CGImage?)?
    private let loadCover: (String) async -> URL?
    let version: ArchiveVersion
    let projectName: String
    /// Sürümün listede düştüğü iş ve tabla (`BuildRules.groups`).
    let buildID: String?
    let plate: BuildPlate?
    let app: AppModel
    private let control: PrintControlModel

    init(version: ArchiveVersion, projectName: String, buildID: String? = nil, plate: BuildPlate? = nil, app: AppModel, control: PrintControlModel,
         readPreview: (() async -> CGImage?)? = nil,
         loadCover: @escaping (String) async -> URL? = { await CoverLoader.shared.cover(for: $0) }) {
        self.version = version
        self.projectName = projectName
        self.buildID = buildID
        self.plate = plate
        self.app = app
        self.control = control
        self.readPreview = readPreview
        self.loadCover = loadCover
        super.init(id: version.id)
        forward(control.objectWillChange)
    }

    var isFinal: Bool { version.isFinal }
    /// Sakla işaretli sürüm yerini yeni baskı alsa da silinmez (kit PB-12).
    var isKept: Bool { version.keep }
    var detail: String { [plate?.title, version.label, ArchiveDate.text(version.created)].compactMap { $0 }.joined(separator: " · ") }
    var note: String? { version.note.isEmpty ? nil : version.note }
    var canPrint: Bool { control.canSend }
    var printHelp: String { control.sendBlocker ?? "A1’e gönder ve başlat" }
    var sourceURL: URL? { version.source.isEmpty ? nil : ExternalLinks.makerWorldModel(version.source) }

    // İş kuralı: docs/memory-bank/print-builds.md (PB-05, PB-06), kit reposunda.
    private var attempts: [PrintJob] { app.jobs.filter { $0.version_id == version.id && $0.isAttempt } }
    /// Gönderim kaydı da sürümü kullanır; yalnız hiç gönderilmemiş sürüm silinir.
    var canDelete: Bool { !app.jobs.contains { $0.version_id == version.id && !$0.isPrepared } }
    var canMarkFinal: Bool { !version.isFinal && attempts.contains { $0.state == "FINISH" } }
    func openBuild() { if let buildID { onNavigate?(.sheet(.build(buildID))) } }
    func showPlates() { onNavigate?(.sheet(.plates(version))) }

    func markFinal() async {
        let version = version, versions = app.versions, jobs = app.jobs
        guard let result = await app.perform({ try $0.setFinal(version, versions: versions, jobs: jobs) }) else { return }
        do { try await app.data.write(versions: result.versions, modelFeedback: result.feedback.map { [$0] } ?? []) } catch {
            app.feedback.show(error: "Nihai sürüm kaydedilemedi: " + AppFailure.describe(error))
        }
    }

    // İş kuralı: docs/memory-bank/print-builds.md (PB-12), kit reposunda.
    func setKept(_ keep: Bool) async {
        do { try await app.data.write(versions: [RetentionRules.keeping(version, keep)]) } catch {
            app.feedback.show(error: "Sürümün saklama işareti kaydedilemedi: " + AppFailure.describe(error))
        }
    }

    /// Silme onayı listenin sorusunda alınır (`VersionsViewModel.deleting`).
    var onRequestDelete: ((VersionRowViewModel) -> Void)?
    func requestDelete() { onRequestDelete?(self) }

    func confirmDelete() async {
        do { try await remove() } catch { app.feedback.show(error: ArchiveError.describe(error)) }
    }

    /// Dosyalar silinmeden önce kayıtların yazıma hazır olduğu denetlenir; kaydı silinemeyecek sürümün dosyası silinmez.
    func remove() async throws {
        do { try app.data.ready() } catch { throw ArchiveError((error as? AppFailure)?.message ?? AppFailure.describe(error)) }
        let version = version, jobs = app.jobs
        guard let prepared = await app.perform({ try $0.removeVersion(version, jobs: jobs) }) else {
            throw ArchiveError(app.feedback.error ?? "Sürüm silinemedi.")
        }
        do { try await app.data.write(deletingJobs: prepared, deletingVersions: [version.id]) } catch {
            throw ArchiveError("Sürüm kaydı kayıtlardan silinemedi: " + AppFailure.describe(error))
        }
    }

    // Kaynak önceliğinin gerekçesi: docs/memory-bank/version-previews.md.
    func loadPreview() async {
        guard !didLoad else { return }
        didLoad = true
        let id = version.id
        if let readPreview {
            preview = await readPreview()
        } else {
            let app = app
            // Sürümün dosyaları değişmez; değişen dosyanın önizlemesini `versionPreview` özetle reddeder.
            preview = await VersionPreviewLoader.shared.preview(key: id) {
                try? await app.archive { $0.versionPreview(id) }
            }
        }
        guard !Task.isCancelled else { didLoad = false; return }
        if preview == nil, let modelID = ExternalLinks.makerWorldModelID(version.source) {
            cover = await loadCover(modelID)
        }
    }

    func verifyStoredFile() async { verification = await control.verifyStoredFile(version) }

    func print() async { await control.requestSend(version) }

    /// Dosya arşivdeki özetiyle eşleşmiyorsa açılmaz.
    func openInStudio() async {
        let id = version.id
        guard let path = await app.perform({ try $0.verifiedFile(id) }) else { return }
        do {
            try await app.workspace.openInStudio(path)
        } catch {
            // Studio'nun bulunamaması kendi metnini taşır; sistemin açma hatası kullanıcıya bir şey söylemez.
            app.feedback.show(error: (error as? AppFailure)?.message ?? "Bambu Studio dosyayı açamadı; Studio'yu açıp yeniden dene.")
        }
    }

    /// Sürüm kaydı kayıt dosyasındadır; dosyaları yalnız onu ekleyen arşivde bulunur.
    func reveal() async {
        let id = version.id
        do {
            guard let path = try await app.archive({ try $0.files(id)?.path }) else {
                return app.feedback.show(error: "Sürümün dosyaları bu arşivde yok; dosyayı sürüm olarak yeniden içe aktarın.")
            }
            if !app.workspace.reveal(path) { app.feedback.show(error: "Sürümün dosyası arşiv klasöründe bulunamadı: " + path) }
        } catch {
            app.feedback.show(error: ArchiveError.describe(error))
        }
    }

    func openSource() {
        if let sourceURL { onOpenURL?(sourceURL) }
    }
}
