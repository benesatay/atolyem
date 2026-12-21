import Foundation
import Combine
import AtolyemKit

/// Makaralar, ürün verisi, baskılar, işler, projeler, sürümler ve model geri bildirimi; kayıtlar bu nesneyle okunur ve kit
/// kurallarıyla (`FilamentRules`, `CatalogRules`, `ArchiveStore`) yazılır.
// İş kuralı: docs/memory-bank/filament-products.md (FG-03).
@MainActor final class RecordData: ObservableObject {
    static let loadingMessage = "Kayıtlar henüz yüklenmedi; biraz sonra yeniden dene."
    @Published private(set) var spools: [StoredFilament] = []
    @Published private(set) var products: [FilamentProduct] = []
    /// En yeni iş önce.
    @Published private(set) var jobs: [PrintJob] = []
    /// En yeni iş önce.
    @Published private(set) var builds: [PrintBuild] = []
    @Published private(set) var projects: [Project] = []
    /// En yeni sürüm önce.
    @Published private(set) var versions: [ArchiveVersion] = []
    /// Geri bildirim ve öneriler yalnız `catalog` açıkken dinlenir; katalogun kendisi Mac'te yereldir.
    @Published private(set) var modelFeedback: [CatalogFeedback] = []
    @Published private(set) var recommendations: [CatalogRecommendation] = []
    /// Ajanın geri alınabilir temizlikleri; en yeni önce (PB-10).
    @Published private(set) var cleanups: [Cleanup] = []
    /// Bütün koleksiyonların ilk yanıtı geldi; yazım ondan önce reddedilir, çünkü kurallar eksik listeyle denetlenemez.
    @Published private(set) var isLoaded = false
    /// Model geri bildirimini ve önerileri dinler; kataloğu gösteren uygulama açar.
    let catalog: Bool
    private var store: (any RecordStore)?
    private var started = false
    private let feedback: Feedback
    private var listeners: [RecordListener] = []
    private var received: Set<String> = []
    /// Dinleyicinin son verdiği listeler; yayımlanan listeler bunlara yanıtı beklenen yazımlar eklenerek çıkar.
    private var confirmed = Lists()
    private var pending: [Staged] = []

    init(store: (any RecordStore)?, feedback: Feedback, catalog: Bool = false) {
        self.store = store; self.feedback = feedback; self.catalog = catalog
    }

    /// Koleksiyonları dinlemeye başlar; ikinci çağrı etkisizdir. Depo yoksa dinleme depo verilince başlar.
    func start() {
        started = true
        guard listeners.isEmpty, let store else { return }
        listeners = [
            store.listen(StoredFilament.self) { [weak self] in self?.receive($0) { $0.confirmed.spools = $1 } },
            store.listen(FilamentProduct.self) { [weak self] in self?.receive($0) { $0.confirmed.products = $1 } },
            store.listen(PrintJob.self) { [weak self] in self?.receive($0) { $0.confirmed.jobs = $1 } },
            store.listen(PrintBuild.self) { [weak self] in self?.receive($0) { $0.confirmed.builds = $1 } },
            store.listen(Project.self) { [weak self] in self?.receive($0) { $0.confirmed.projects = $1 } },
            store.listen(ArchiveVersion.self) { [weak self] in self?.receive($0) { $0.confirmed.versions = $1 } },
            store.listen(Cleanup.self) { [weak self] in self?.receive($0) { $0.confirmed.cleanups = $1 } },
        ]
        guard catalog else { return }
        listeners += [
            store.listen(CatalogFeedback.self) { [weak self] in self?.receive($0) { $0.confirmed.feedback = $1 } },
            store.listen(CatalogRecommendation.self) { [weak self] in self?.receive($0) { $0.confirmed.recommendations = $1 } },
        ]
    }

    /// Arşiv değişti: eski deponun listeleri ve yanıt bekleyen yazımları bırakılır, kayıtlar yeni depodan okunur.
    func use(_ store: any RecordStore) {
        listeners.forEach { $0.cancel() }
        listeners = []
        received = []
        confirmed = Lists()
        pending = []
        self.store = store
        isLoaded = false
        publish()
        if started { start() }
    }

    /// Makaralar ürün aralıklarıyla, marka, malzeme ve renge göre.
    var filaments: [Filament] { Self.filaments(spools, products: products) }

    static func filaments(_ spools: [StoredFilament], products: [FilamentProduct]) -> [Filament] {
        spools.map { $0.spool(products: products) }.sorted { ($0.brand, $0.material, $0.color, $0.id) < ($1.brand, $1.material, $1.color, $1.id) }
    }

    func job(_ id: String) -> PrintJob? { jobs.first { $0.id == id } }

    func version(_ id: String) -> ArchiveVersion? { versions.first { $0.id == id } }

    func build(_ id: String) -> PrintBuild? { builds.first { $0.id == id } }

    /// Bitişte işin beğenisi yalnız son tabla basılınca sorulur (PB-05).
    func reviewableBuild(for job: PrintJob) -> String? {
        guard let build = job.build_id.flatMap(build), BuildRules.progress(build, jobs: jobs).awaitsReview else { return nil }
        return build.id
    }

    /// Dinlenen koleksiyonlar; hepsinin ilk yanıtı gelince yazım açılır.
    static let collections = [StoredFilament.collection, FilamentProduct.collection, PrintJob.collection, PrintBuild.collection, Project.collection,
                              ArchiveVersion.collection, Cleanup.collection]
    static let catalogCollections = [CatalogFeedback.collection, CatalogRecommendation.collection]
    var collections: [String] { Self.collections + (catalog ? Self.catalogCollections : []) }

    private struct Lists {
        var spools: [StoredFilament] = [], products: [FilamentProduct] = [], jobs: [PrintJob] = [], builds: [PrintBuild] = []
        var projects: [Project] = [], versions: [ArchiveVersion] = [], cleanups: [Cleanup] = []
        var feedback: [CatalogFeedback] = [], recommendations: [CatalogRecommendation] = []
    }

    private func receive<Record: StoredRecord>(_ result: Result<[Record], Error>, assign: (RecordData, [Record]) -> Void) {
        switch result {
        case .failure(let error):
            feedback.show(error: "Kayıtlar okunamadı: " + AppFailure.describe(error))
        case .success(let records):
            assign(self, records)
            received.insert(Record.collection)
            publish()
            if received.count == collections.count, !isLoaded { isLoaded = true }
        }
    }

    /// Bekleyen yazım, araya giren eski bir dinleyici yanıtıyla geri alınmaz; yazıcı gözlemi bir sonraki raporda aynı işi bulur.
    private func publish() {
        var spools = confirmed.spools, products = confirmed.products, jobs = confirmed.jobs, builds = confirmed.builds
        var projects = confirmed.projects, versions = confirmed.versions, cleanups = confirmed.cleanups
        var modelFeedback = confirmed.feedback, recommendations = confirmed.recommendations
        for staged in pending {
            for job in staged.jobs { jobs.removeAll { $0.id == job.id }; jobs.append(job) }
            jobs.removeAll { staged.deletingJobs.contains($0.id) }
            for build in staged.builds { builds.removeAll { $0.id == build.id }; builds.append(build) }
            for spool in staged.spools { spools.removeAll { $0.id == spool.id }; spools.append(spool) }
            spools.removeAll { staged.deletingSpools.contains($0.id) }
            for product in staged.products { products.removeAll { $0.id == product.id }; products.append(product) }
            for project in staged.projects { projects.removeAll { $0.id == project.id }; projects.append(project) }
            projects.removeAll { staged.deletingProjects.contains($0.id) }
            for version in staged.versions { versions.removeAll { $0.id == version.id }; versions.append(version) }
            versions.removeAll { staged.deletingVersions.contains($0.id) }
            for cleanup in staged.cleanups { cleanups.removeAll { $0.id == cleanup.id }; cleanups.append(cleanup) }
            cleanups.removeAll { staged.deletingCleanups.contains($0.id) }
            for item in staged.feedback { modelFeedback.removeAll { $0.id == item.id }; modelFeedback.append(item) }
            for day in staged.recommendations { recommendations.removeAll { $0.id == day.id }; recommendations.append(day) }
        }
        if self.spools != spools { self.spools = spools }
        if self.products != products { self.products = products }
        let sorted = Self.sorted(jobs)
        if self.jobs != sorted { self.jobs = sorted }
        builds.sort { ($0.created, $0.id) > ($1.created, $1.id) }
        if self.builds != builds { self.builds = builds }
        projects.sort { $0.id < $1.id }
        if self.projects != projects { self.projects = projects }
        versions.sort { ($0.created, $0.id) > ($1.created, $1.id) }
        if self.versions != versions { self.versions = versions }
        cleanups.sort { ($0.created, $0.id) > ($1.created, $1.id) }
        if self.cleanups != cleanups { self.cleanups = cleanups }
        modelFeedback.sort { $0.id < $1.id }
        if self.modelFeedback != modelFeedback { self.modelFeedback = modelFeedback }
        recommendations.sort { $0.id < $1.id }
        if self.recommendations != recommendations { self.recommendations = recommendations }
    }

    /// Dinleyicinin son verdiği listeler; yanıt bekleyen yazımlar girmez, ek okuma yapılmaz. Listeler gelmeden ya da geri bildirimi
    /// dinlemeyen uygulamada (`catalog` kapalı) `nil`, çünkü eksik yedek dosyadakinin yerine geçerdi.
    var backup: RecordBackup? {
        guard isLoaded, catalog else { return nil }
        return RecordBackup(projects: confirmed.projects, versions: confirmed.versions, jobs: confirmed.jobs, builds: confirmed.builds,
                           filaments: confirmed.spools, filament_products: confirmed.products, feedback: confirmed.feedback,
                           recommendations: confirmed.recommendations, cleanups: confirmed.cleanups)
    }

    private static func sorted(_ jobs: [PrintJob]) -> [PrintJob] {
        jobs.sorted { ($0.started, $0.id) > ($1.started, $1.id) }
    }

    // MARK: - Kurallı yazımlar

    /// Yeni ya da düzenlenen makaralar ve ürün aralığı (FI-01, FI-02).
    func save(_ spools: [Filament], product: FilamentProduct? = nil) async throws {
        try ready()
        let current = filaments
        let saved = try spools.map { spool in
            let valid = try FilamentRules.validated(spool)
            try FilamentRules.validateEdit(from: current.first { $0.id == valid.id }, to: valid, jobs: jobs)
            return valid
        }
        try await commit(stage(spools: saved, products: product.map { [$0] } ?? []))
    }

    func delete(_ id: String) async throws {
        try ready()
        try FilamentRules.validateDelete(id, jobs: jobs)
        try await commit(stage(deletingSpools: [id]))
    }

    /// Baskı sonrası makara kontrolü; iş ve makaralar tek yazımda (FB-04, FI-05). Makaralar baskının işteki tablasına yazılır.
    func answerCheck(jobID: String, checks: [FilamentCheck]) async throws {
        try ready()
        guard let job = job(jobID) else { throw AppFailure(message: "Baskı bulunamadı; liste yenilendikten sonra yeniden deneyin.") }
        let result = try FilamentRules.answer(checks, plate: job.build_plate ?? 1, for: job, inventory: filaments, jobs: jobs)
        try await commit(stage(jobs: [result.job], spools: result.filaments))
    }

    /// Makarası hatırlanmayan baskının kontrolü kalıcı kapanır; iş ve serbest kalan makaralar tek yazımda (FB-05, FI-06).
    func dismissCheck(jobID: String) async throws {
        try ready()
        guard let job = job(jobID) else { throw AppFailure(message: "Baskı bulunamadı; liste yenilendikten sonra yeniden deneyin.") }
        let result = try FilamentRules.dismiss(job, inventory: filaments, jobs: jobs)
        try await commit(stage(jobs: [result.job], spools: result.filaments))
    }

    /// Kit'in döndürdüğü iş ve makara kayıtları; beklemeden listelere işlenir, yazım arkada sürer. Yazıcı olayları yazımın
    /// yanıtını beklemez; reddedilen yazım hata olarak gösterilir ve listeler dosyadaki haline döner.
    func record(jobs: [PrintJob] = [], spools: [Filament] = [], deletingJobs: [String] = [], builds: [PrintBuild] = []) throws {
        try ready()
        let changes = stage(jobs: jobs, spools: spools, deletingJobs: deletingJobs, builds: builds)
        Task { [weak self] in
            do { try await self?.commit(changes) } catch { self?.feedback.show(error: "Baskı kaydı yazılamadı: " + AppFailure.describe(error)) }
        }
    }

    /// İşin beğenisi (PB-05).
    func review(buildID: String, liked: Bool) async throws {
        try ready()
        guard let build = build(buildID) else { throw AppFailure(message: "İş bulunamadı; liste yenilendikten sonra yeniden deneyin.") }
        try await commit(stage(builds: [try BuildRules.review(build, liked: liked, jobs: jobs)]))
    }

    /// Tablası kanıtlanamayan baskının tablası; bir kez sorulur (PB-03).
    func assign(jobID: String, plate: Int) async throws {
        try ready()
        guard let job = job(jobID), let build = job.build_id.flatMap(build) else {
            throw AppFailure(message: "Baskı bulunamadı; liste yenilendikten sonra yeniden deneyin.")
        }
        try await commit(stage(jobs: [try BuildRules.assign(job, plate: plate, in: build)]))
    }

    /// Sürümü, işi ve baskısı olmayan projenin kaydını siler; klasörü bundan önce silinir.
    // İş kuralı: docs/memory-bank/print-builds.md (PB-09), kit reposunda.
    func deleteProject(_ id: String) async throws {
        try ready()
        guard projects.contains(where: { $0.id == id }) else { throw AppFailure(message: "Proje bulunamadı; liste yenilendikten sonra yeniden deneyin.") }
        guard !versions.contains(where: { $0.project == id }), !builds.contains(where: { $0.project == id }), !jobs.contains(where: { $0.project == id }) else {
            throw AppFailure(message: "Sürümü ya da baskısı olan proje silinmez.")
        }
        try await commit(stage(deletingProjects: [id]))
    }

    /// Kit'in döndürdüğü kayıtları yazar ve yazımın bitmesini bekler.
    func write(jobs: [PrintJob] = [], spools: [Filament] = [], deletingJobs: [String] = [], builds: [PrintBuild] = [], projects: [Project] = [],
               versions: [ArchiveVersion] = [], deletingVersions: [String] = [], modelFeedback: [CatalogFeedback] = [],
               recommendations: [CatalogRecommendation] = []) async throws {
        try ready()
        try await commit(stage(jobs: jobs, spools: spools, deletingJobs: deletingJobs, builds: builds, projects: projects, versions: versions,
                               deletingVersions: deletingVersions, feedback: modelFeedback, recommendations: recommendations))
    }

    /// Arşive dosya yazan işlem bundan önce çağrılır; kaydı yazılamayacak dosya arşive girmez.
    func ready() throws {
        guard isLoaded else { throw AppFailure(message: Self.loadingMessage) }
    }

    private struct Staged {
        let id = UUID()
        let jobs: [PrintJob], spools: [StoredFilament], products: [FilamentProduct], deletingJobs: [String], deletingSpools: [String]
        let builds: [PrintBuild], projects: [Project], versions: [ArchiveVersion], deletingVersions: [String], deletingProjects: [String]
        let feedback: [CatalogFeedback], recommendations: [CatalogRecommendation]
        let cleanups: [Cleanup], deletingCleanups: [String]
        var changes: [RecordChange] {
            feedback.map { RecordChange.set($0) } + recommendations.map { RecordChange.set($0) }
                + projects.map { RecordChange.set($0) } + versions.map { RecordChange.set($0) }
                + builds.map { RecordChange.set($0) } + jobs.map { RecordChange.set($0) } + spools.map { RecordChange.set($0) } + products.map { RecordChange.set($0) }
                + deletingJobs.map { RecordChange.delete(PrintJob.self, id: $0) } + deletingSpools.map { RecordChange.delete(StoredFilament.self, id: $0) }
                + deletingVersions.map { RecordChange.delete(ArchiveVersion.self, id: $0) } + deletingProjects.map { RecordChange.delete(Project.self, id: $0) }
                + cleanups.map { RecordChange.set($0) } + deletingCleanups.map { RecordChange.delete(Cleanup.self, id: $0) }
        }
    }

    private func stage(jobs: [PrintJob] = [], spools: [Filament] = [], products: [FilamentProduct] = [],
                       deletingJobs: [String] = [], deletingSpools: [String] = [], builds: [PrintBuild] = [], projects: [Project] = [],
                       versions: [ArchiveVersion] = [], deletingVersions: [String] = [], deletingProjects: [String] = [],
                       feedback: [CatalogFeedback] = [], recommendations: [CatalogRecommendation] = [],
                       cleanups: [Cleanup] = [], deletingCleanups: [String] = []) -> Staged {
        let staged = Staged(jobs: jobs, spools: spools.map(StoredFilament.init), products: products,
                            deletingJobs: deletingJobs, deletingSpools: deletingSpools, builds: builds, projects: projects, versions: versions,
                            deletingVersions: deletingVersions, deletingProjects: deletingProjects,
                            feedback: feedback, recommendations: recommendations, cleanups: cleanups, deletingCleanups: deletingCleanups)
        pending.append(staged)
        publish()
        return staged
    }

    private func commit(_ staged: Staged) async throws {
        defer { pending.removeAll { $0.id == staged.id }; publish() }
        guard let store else { throw AppFailure(message: Self.loadingMessage) }
        try await store.apply(staged.changes)
    }
}

extension RecordData {
    /// Ajanın temizliği: kayıtlar silinir, geri alma için temizlik kaydı aynı yazımda eklenir (PB-10).
    // İş kuralı: docs/memory-bank/print-builds.md (PB-10), kit reposunda.
    func write(cleanup: Cleanup) async throws {
        try ready()
        try await commit(stage(deletingJobs: cleanup.jobs.map(\.id), deletingVersions: cleanup.versions.map(\.id),
                               deletingProjects: cleanup.projects.map(\.id), cleanups: [cleanup]))
    }

    /// Temizliğin kayıtlarını geri yazar ve temizlik kaydını siler; Mac dosyaları bundan sonra yerine koyar.
    func undo(cleanupID: String) async throws -> Cleanup {
        try ready()
        guard let cleanup = cleanups.first(where: { $0.id == cleanupID }) else {
            throw AppFailure(message: "Temizlik bulunamadı; liste yenilendikten sonra yeniden deneyin.")
        }
        try CleanupRules.validateRestore(cleanup, versions: versions, projects: projects)
        try await commit(stage(jobs: cleanup.jobs, projects: cleanup.projects, versions: cleanup.versions, deletingCleanups: [cleanup.id]))
        return cleanup
    }

    /// Süresi dolan temizliklerin kaydı; geri alma kapanır.
    func expire(cleanupIDs: [String]) async throws {
        try ready()
        try await commit(stage(deletingCleanups: cleanupIDs))
    }
}
