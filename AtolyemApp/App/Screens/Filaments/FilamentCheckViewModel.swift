import Foundation
import AtolyemKit

@MainActor final class FilamentCheckViewModel: ScreenModel {
    typealias PreviewReader = @Sendable (_ versionID: String) async throws -> [PlatePreview]

    let job: PrintJob
    @Published var filamentDrafts: [FilamentCheckDraft] = []
    @Published private(set) var plan: SpoolCheckPlan?
    @Published private(set) var selectedSpoolID = ""
    /// Yazıcının iş başında bildirdiği makara; Studio profil adı bilinmiyorsa bildirilen marka ve tür.
    @Published private(set) var reportedName: String?
    @Published private(set) var reportedHex: String?
    @Published private(set) var filamentsLoaded = false
    @Published private(set) var checkPending = false
    @Published private(set) var filamentFailure: String?
    /// Sorulan baskı ve dilimdeki plakası; kullanıcı hangi baskıyı yanıtladığını bunlardan tanır (FB-05).
    @Published private(set) var checkedPrint: CheckedPrint?
    @Published private(set) var slicedPlate: PlateGalleryViewModel?
    private let catalog: FilamentCatalog
    private let readPreviews: PreviewReader

    init(job: PrintJob, app: AppModel, catalog: FilamentCatalog = .studio, readPreviews: PreviewReader? = nil) {
        self.job = job
        self.catalog = catalog
        self.readPreviews = readPreviews ?? { [weak app] id in
            guard let app else { return [] }
            return try await app.archive { try ThreeMF.platePreviews($0.verifiedFile(id, sliced: true)) }
        }
        super.init(app: app)
    }

    /// Kayıtlar kayıt dosyasından gelen listelerdedir; dosya henüz yüklenmediyse form boş çizilmez, nedeni gösterilir.
    // Karar gerekçesi: docs/memory-bank/filament-feedback.md (D-01).
    func loadFilaments() async {
        filamentFailure = nil
        guard app.data.isLoaded else {
            filamentFailure = RecordData.loadingMessage
            return
        }
        let job = app.data.job(self.job.id) ?? self.job, inventory = app.filaments
        let plan = SpoolCheckPlan(reported: job.spool, assigned: inventory.filter { job.filamentIDs.contains($0.id) }, inventory: inventory)
        self.plan = plan
        reportedName = job.spool.flatMap(catalog.name(for:))
        reportedHex = job.spool?.tray_color
        selectedSpoolID = plan.preselected?.id ?? ""
        filamentDrafts = plan.drafts(choosing: selectedSpoolID)
        checkPending = job.awaitsFilamentCheck
        checkedPrint = CheckedPrint(job: job, title: app.title(for: job), build: job.build_id.flatMap(app.data.build))
        slicedPlate = slicedPlate ?? job.version_id.map { slicedPlateCard(versionID: $0, slicePlate: job.filaments.first?.plate) }
        filamentsLoaded = true
    }

    /// Baskının dosyadaki plakası gönderimde makarayla yazılır; yazılmamışsa yalnız tek plakalı dosyada bellidir.
    private func slicedPlateCard(versionID: String, slicePlate: Int?) -> PlateGalleryViewModel {
        let read = readPreviews
        return PlateGalleryViewModel(versionID: versionID) {
            let previews = try await read(versionID)
            let matched = slicePlate.map { number in previews.filter { $0.number == number } } ?? (previews.count == 1 ? previews : [])
            guard !matched.isEmpty else { throw ArchiveError("Bu baskının dosyadaki plakası bilinmiyor.") }
            return matched
        }
    }

    func selectSpool(_ id: String) {
        guard let plan, plan.needsChoice else { return }
        selectedSpoolID = id
        filamentDrafts = plan.drafts(choosing: id)
    }

    var filamentCheckReady: Bool {
        filamentsLoaded && (!checkPending || (!filamentDrafts.isEmpty && filamentDrafts.allSatisfy(\.isComplete)))
    }

    var canDismissCheck: Bool { filamentsLoaded && checkPending }

    @discardableResult
    func saveFilaments() async -> Bool {
        guard filamentsLoaded, filamentCheckReady else { return false }
        guard checkPending else { return true }
        do { try await app.data.answerCheck(jobID: job.id, checks: filamentDrafts.map(\.check)) } catch {
            show(error: AppFailure.describe(error))
            return false
        }
        checkPending = false
        showToast("Filament kontrolü kaydedildi")
        return true
    }

    /// Kullanıcı makarayı hatırlamıyor: baskı bir daha sorulmaz, makarası bilinmiyor kalır.
    // İş kuralı: docs/memory-bank/filament-feedback.md (FB-05).
    @discardableResult
    func dismissCheck() async -> Bool {
        guard canDismissCheck else { return false }
        do { try await app.data.dismissCheck(jobID: job.id) } catch {
            show(error: AppFailure.describe(error))
            return false
        }
        checkPending = false
        showToast("Bu baskının makarası bir daha sorulmayacak")
        return true
    }
}
