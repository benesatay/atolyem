import Foundation
import Combine
import AtolyemKit

/// Uygulama geneli state: arşiv erişimi, kayıtlar ve yazıcı bağlantısı. Ekranların durumu kendi view model'lerindedir.
@MainActor final class AppModel: ObservableObject {
    /// Makaralar, ürün verisi, baskılar, projeler ve sürümler `data`'dan gelir, kaynakları arşivdeki kayıt dosyasıdır; katalog `catalog`'dan, Mac'teki dosyadan.
    @Published private(set) var filaments: [Filament] = []
    @Published private(set) var filamentProducts: [FilamentProduct] = []
    @Published private(set) var jobs: [PrintJob] = []
    @Published private(set) var pendingFilamentJobs: [PrintJob] = []
    /// En yeni iş önce; tablaları ve beğenisi kayıt dosyasındadır, ilerleme `BuildRules.progress` ile denemelerden çıkar.
    @Published private(set) var builds: [PrintBuild] = []
    @Published private(set) var projects: [Project] = []
    /// En yeni sürüm önce; dosyaları arşivdedir (`ArchiveStore.files`).
    @Published private(set) var versions: [ArchiveVersion] = []
    @Published private(set) var models: [CatalogModel] = []
    /// İşin yazıcıdaki dosya adı; makinede kalır, kayıt dosyasına girmez.
    @Published private(set) var jobFiles: [String: String] = [:]
    @Published var monitor = MonitorState.disconnected
    @Published var busy = false
    @Published var booted = false
    /// Arşiv seçilmeden `nil`; pencere kurulum ekranını gösterir.
    @Published var root: String?
    let feedback: Feedback
    let workspace: any Workspace
    let data: RecordData
    /// MakerWorld koleksiyonlarının yerel kataloğu (FG-05).
    let catalog: LocalCatalog
    /// Biten baskının "Beğendin mi?" sorusunu açar.
    weak var coordinator: (any Coordinator<AppRoute>)?
    let defaults: UserDefaults
    private var store: ArchiveStore?
    /// Arşiv değişince kayıtlar yeni arşivin dosyasından okunur; testler bellekteki depoyu verir.
    private let makeRecords: @MainActor (String) -> any RecordStore
    private var timer: Timer?, refreshing = false
    private var printer: PrinterMonitor?
    /// Bağlı yazıcıya komut ve dosya gönderen yol; bağlı değilken `nil`. Testler sahtesini atar.
    var channel: (any PrinterChannel)?
    /// Bağlantı kurulduğundaki seri; alanlar sonradan düzenlense de gönderim kaydı bu yazıcıya yazılır.
    var connectedSerial = ""
    /// Her bağlantıda yenilenir; kapatılmış izleyicinin geç gelen olayları yok sayılır.
    private(set) var printerSession = UUID()
    private lazy var printedFiles = PrintedFileCapture(app: self)
    /// Bekleyen kontroller kayıt listesi ilk geldiğinde açılış sırası olarak gösterilir (FB-03).
    private var checksRestored = false
    private lazy var buildLinks = BuildReconciler(app: self)
    private(set) lazy var backups = RecordBackupWriter(app: self)
    private(set) lazy var cleanups = AgentCleanups(app: self)
    private let cameraFolder: URL
    /// Uygulama boyunca yaşar; baskı sürerken kareleri ekran açık olmasa da kaydeder.
    private(set) lazy var camera = CameraFeed(app: self, store: CameraFrameStore(root: cameraFolder))
    private(set) lazy var retention = ArchiveRetention(app: self, defaults: defaults)
    private var subscriptions: [AnyCancellable] = []

    /// Kayıt dosyası arşivle birlikte açılışta seçilir; uygulama kurulmadan önce de okunur.
    nonisolated static func savedRoot(_ defaults: UserDefaults = .standard) -> String? {
        ProcessInfo.processInfo.environment["ATOLYEM_ARCHIVE"] ?? defaults.string(forKey: "archiveRoot")
    }

    /// Varsayılanlar ana aktörde kurulur; parametre varsayılanı olarak yazılamaz.
    init(feedback: Feedback, workspace: (any Workspace)? = nil, defaults: UserDefaults = .standard, catalog: LocalCatalog, data: RecordData,
         records: (@MainActor (String) -> any RecordStore)? = nil, cameraFolder: URL = CameraFrameStore.defaultRoot) {
        self.feedback = feedback
        self.cameraFolder = cameraFolder
        makeRecords = records ?? { LocalRecordStore(url: LocalRecordStore.url(archive: $0)) }
        self.workspace = workspace ?? SystemWorkspace()
        self.defaults = defaults
        self.data = data
        self.catalog = catalog
        root = Self.savedRoot(defaults)
        data.$spools.combineLatest(data.$products).sink { [weak self] spools, products in
            self?.assign(\.filaments, RecordData.filaments(spools, products: products))
            self?.assign(\.filamentProducts, products)
        }.store(in: &subscriptions)
        data.$jobs.sink { [weak self] jobs in self?.received(jobs, loaded: data.isLoaded) }.store(in: &subscriptions)
        data.$builds.sink { [weak self] in self?.assign(\.builds, $0) }.store(in: &subscriptions)
        data.$projects.sink { [weak self] in self?.assign(\.projects, $0) }.store(in: &subscriptions)
        data.$versions.sink { [weak self] in self?.assign(\.versions, $0) }.store(in: &subscriptions)
        catalog.$contents.sink { [weak self] in self?.assign(\.models, $0.models) }.store(in: &subscriptions)
        data.$projects.combineLatest(data.$isLoaded).sink { [weak self] projects, loaded in
            if loaded { self?.removeUnlistedEmptyProjects(listed: Set(projects.map(\.id))) }
        }.store(in: &subscriptions)
        data.$cleanups.combineLatest(data.$versions, data.$projects, data.$isLoaded).sink { [weak self] _, _, _, loaded in
            guard loaded, let self else { return }
            Task { await self.cleanups.run() }
        }.store(in: &subscriptions)
        data.$versions.combineLatest(data.$jobs, data.$isLoaded).sink { [weak self] _, _, loaded in
            guard loaded, let self else { return }
            Task { await self.retention.run() }
        }.store(in: &subscriptions)
        data.$isLoaded.removeDuplicates().sink { [weak self] loaded in
            guard let self else { return }
            if !loaded { checksRestored = false; buildLinks.reset(); return }
            received(data.jobs, loaded: true)
            Task { await self.buildLinks.run() }
        }.store(in: &subscriptions)
        _ = camera
    }

    // MARK: - Türetilmiş durum

    var report: PrinterReport { monitor.data }
    var connection: String {
        switch monitor.status {
        case .connected: monitor.stale ? "Bağlı · güncel veri bekleniyor" : "Bağlı · canlı"
        case .connecting: "Bağlanıyor"
        case .error: "Bağlantı hatası"
        case .disconnected: "Bağlı değil"
        }
    }
    var isPrinting: Bool { JobState.stoppable.contains(report.gcode_state ?? "") }

    func projectName(_ id: String) -> String { Self.projectName(id, in: projects) }

    func title(for job: PrintJob) -> String { Self.title(for: job, projects: projects, files: jobFiles) }

    /// Projenin kayıtlı adı; proje silinmişse kimliği.
    static func projectName(_ id: String, in projects: [Project]) -> String {
        projects.first { $0.id == id }?.name ?? id
    }

    /// Sürüme bağlı işte proje adı, değilse yazıcıdaki dosya adı.
    static func title(for job: PrintJob, projects: [Project], files: [String: String]) -> String {
        if let project = job.project, !project.isEmpty { return projectName(project, in: projects) }
        return files[job.id].flatMap { $0.isEmpty ? nil : $0 } ?? "Baskı"
    }

    // MARK: - Arşiv

    func start() async {
        guard !booted, let root else { return }
        do {
            store = try await Task.detached { try ArchiveStore(root: root) }.value
            booted = true
            if data.isLoaded { removeUnlistedEmptyProjects(listed: Set(data.projects.map(\.id))) }
            await refresh()
            await buildLinks.run()
            await cleanups.run()
            await retention.run()
            timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in Task { @MainActor in await self?.refresh() } }
        } catch {
            let denied = ArchiveAccess.failure(root: root)
            feedback.show(error: denied?.message ?? ArchiveError.describe(error), settings: denied?.settings)
        }
    }

    /// Kaydı silinen sürümsüz projenin boş klasörü kaldırılır; dosya taşıyan klasöre dokunulmaz.
    // İş kuralı: docs/memory-bank/print-builds.md (PB-09), kit reposunda.
    private func removeUnlistedEmptyProjects(listed: Set<String>) {
        guard booted else { return }
        Task { _ = try? await archive { try $0.removeUnlistedEmptyProjects(listed: listed) } }
    }

    /// Arşiv bir hatadan sonra kapandıysa yeniden açar; açıksa yalnız yeniler.
    func reload() async {
        if booted { await refresh() } else { await start() }
    }

    /// Boş klasörde yeni arşiv ve boş kayıt dosyası kurulur; seçim reddedilirse açık arşiv olduğu gibi kalır.
    func useArchive(at url: URL) async {
        let path = url.path
        do {
            if try await Task.detached(operation: { try ArchiveStore.prepare(root: path) }).value {
                try LocalRecordStore.createEmpty(url: LocalRecordStore.url(archive: path))
            }
        } catch {
            feedback.show(error: ArchiveError.describe(error))
            return
        }
        root = path
        defaults.set(path, forKey: "archiveRoot")
        data.use(makeRecords(path))
        timer?.invalidate()
        store = nil
        backups = RecordBackupWriter(app: self)
        booted = false
        feedback.dismissError()
        await start()
    }

    func refresh() async {
        guard booted, !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        do {
            assign(\.jobFiles, try await archive { $0.jobFiles() })
        } catch {
            timer?.invalidate()
            timer = nil
            booted = false
            feedback.show(error: ArchiveError.describe(error))
            return
        }
        await backups.run()
        await retention.retryIfWaiting()
    }

    /// Yenileme her 3 sn'de çalışır; değişmeyen değer yeniden atanırsa her ekran yeniden çizilir.
    private func assign<Value: Equatable>(_ path: ReferenceWritableKeyPath<AppModel, Value>, _ value: Value) {
        if self[keyPath: path] != value { self[keyPath: path] = value }
    }

    /// Kayıtlı baskılar değişti; yanıt bekleyen kontroller yönlendiriciye gider. İlk liste açılış sırasıdır (FB-03).
    private func received(_ jobs: [PrintJob], loaded: Bool) {
        assign(\.jobs, jobs)
        guard loaded else { return }
        let pending = jobs.filter(\.awaitsFilamentCheck)
        if !checksRestored {
            checksRestored = true
            pendingFilamentJobs = pending
            if !pending.isEmpty { coordinator?.show(.pendingFilamentChecks(pending, restore: true)) }
        } else if pending.map(\.id) != pendingFilamentJobs.map(\.id) {
            pendingFilamentJobs = pending
            coordinator?.show(.pendingFilamentChecks(pending, restore: false))
        } else {
            pendingFilamentJobs = pending
        }
    }

    /// Arşiv işlemi dosya kopyalayıp özet aldığı için ana aktörün dışında çalışır.
    func archive<T: Sendable>(_ work: @escaping @Sendable (ArchiveStore) throws -> T) async throws -> T {
        guard let store else { throw ArchiveError("Arşiv açık değil. Arşiv klasörünü seçin; yazma iznini kontrol edin.") }
        return try await Task.detached { try work(store) }.value
    }

    /// İşlemi çalıştırır, ardından durumu tazeler; hata `feedback` ile gösterilir ve `nil` döner.
    func perform<T: Sendable>(_ work: @escaping @Sendable (ArchiveStore) throws -> T) async -> T? {
        guard !busy else { refuseWhileBusy(); return nil }
        busy = true
        defer { busy = false }
        do {
            let result = try await archive(work)
            await refresh()
            return result
        } catch {
            feedback.show(error: ArchiveError.describe(error))
            return nil
        }
    }

    /// Sonucu kullanılmayan işlem; başarılıysa `true`.
    @discardableResult
    func run(_ work: @escaping @Sendable (ArchiveStore) throws -> Void) async -> Bool {
        await perform(work) != nil
    }

    /// Arşive dokunmayan uzun işlem (sertifika okuma); sürerken `busy` açık kalır, başka işlem sürüyorsa çalışmaz.
    func whileBusy(_ work: () async -> Void) async {
        guard !busy else { return refuseWhileBusy() }
        busy = true
        await work()
        busy = false
    }

    /// İşlem sürerken basılan buton sessizce düşmez; kullanıcı neden olmadığını görür.
    private func refuseWhileBusy() {
        feedback.showToast(Feedback.busyText, info: true)
    }
}

// MARK: - A1 bağlantısı

extension AppModel {
    /// Erişim kodu Anahtar Zinciri'ne yazılır; bağlantı kurulduysa `true`.
    @discardableResult
    func connect(ip: String, serial: String, secret: String, pin: String) -> Bool {
        let account = ip + ":" + serial
        do {
            let session = UUID()
            let client = try PrinterMonitor(ip: ip, serial: serial, code: secret, pin: pin) { [weak self] event in
                Task { @MainActor in await self?.handle(event, session: session, serial: serial) }
            }
            try Secrets.set(secret, account: account)
            stopPrinter()
            printerSession = session
            printer = client
            connectedSerial = serial
            channel = LivePrinterChannel(monitor: client, makeFileTransfer: {
                try PrinterProtocolValues.fileTransfer(ip: ip, code: Secrets.get(account: account) ?? "", pin: pin)
            }, makeCamera: {
                try PrinterCamera(ip: ip, code: Secrets.get(account: account) ?? "", pin: pin)
            })
            client.start()
            return true
        } catch {
            feedback.show(error: error.localizedDescription)
            return false
        }
    }

    func disconnect() {
        stopPrinter()
        monitor.status = .disconnected
    }

    private func stopPrinter() {
        printer?.stop()
        printer = nil
        channel = nil
        printerSession = UUID()
    }

    /// Rapor arşivin iş gözlemine gider, sonucu kayıt dosyasına yazılır. Biten işin dosyası yazıcıdan alınıp arşivlenir,
    /// ardından "Beğendin mi?" sorulur. Kayıtlar yüklenmeden gözlem yapılmaz; gözlemci ilerlerse iş kaybolur.
    func handle(_ event: PrinterMonitor.Event, session: UUID, serial: String) async {
        guard session == printerSession else { return }
        switch event {
        case .changed(let state):
            monitor = state
        case .printState(let report):
            guard booted else { return }
            guard data.isLoaded else { return }
            await printedFiles.retryPending(session: session)
            let hints = printedFiles.track(report)
            do {
                let jobs = data.jobs
                let result = try await archive { try $0.observe(serial: serial, report: report, jobs: jobs) }
                try record(result, grams: result.ended ? await slicedGrams(result.job) : nil)
                if result.ended, let job = result.job {
                    await printedFiles.capture(job: job.id, file: hints.file, task: hints.task)
                    await refresh()
                    workspace.notify(title: "Baskı bitti", body: "Baskı sonucunu değerlendirebilirsin", id: "job-" + job.id)
                    if let coordinator, let job = data.job(job.id) { coordinator.show(.printFinished(job, build: data.reviewableBuild(for: job))) }
                } else {
                    await refresh()
                }
            } catch {
                feedback.show(error: ArchiveError.describe(error))
            }
        }
    }
}
