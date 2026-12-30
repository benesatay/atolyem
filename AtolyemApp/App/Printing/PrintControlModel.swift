import Foundation
import Combine
import AtolyemKit

/// "Yazdır" akışı ve çalışan işin duraklat/devam/durdur kontrolleri. Ön koşullar canlı rapordan,
/// dosya bütünlüğü arşivden okunur; onay ve hata durumu burada tutulur, view yalnız niyeti iletir.
@MainActor final class PrintControlModel: ScreenModel {
    struct SendRequest: Identifiable {
        let version: ArchiveVersion
        let plates: [SlicedPlate]
        /// İş ekranında tablanın satırından istenen yeniden baskı; yoksa iş kendiliğinden seçilir, soru sorulmaz.
        let reprint: Reprint?
        var id: String { version.id }
        let presentationID = UUID()
    }

    /// Bir işin tablasını o işte yeniden basmak (`BuildIntent.build`).
    struct Reprint: Equatable {
        let buildID: String
        let plateTitle: String
        /// Tablanın dilimdeki plaka numarası; bilinmiyorsa plaka onayda seçilir.
        let slicePlate: Int?
    }

    @Published private(set) var sendRequest: SendRequest?
    /// Yazdır sayfasında gönderilecek sürümün plakaları ve katman önizlemesi.
    @Published private(set) var plates: SendPlatesViewModel?
    @Published var plate = 1 { didSet { filamentReady = false; trayAcknowledged = false; selectedFilamentIDs = preselectedFilamentIDs; plates?.select(plate) } }
    @Published var fileRetryAcknowledged = false
    var requiresFileRetryAcknowledgement: Bool { app.monitor.data.requiresFileRetryAcknowledgement }
    @Published private(set) var sendPhase = ""
    @Published private(set) var transfer: TransferStatus?
    @Published var bedReady = false
    @Published var filamentReady = false
    @Published var selectedFilamentIDs: Set<String> = [] { didSet { filamentReady = false } }
    /// Yazıcıdaki makara dosyanın profilinden farklıysa kullanıcının teyidi.
    @Published var trayAcknowledged = false
    private var requiredByPlate: [Int: Set<String>] = [:]
    /// Dosyanın yuva ayarları; okunamadıysa `slicedFailure` nedeni taşır.
    private var sliced: SlicedFilaments?
    private var slicedFailure: String?
    @Published private(set) var inventory: [Filament] = []
    @Published private(set) var recipe: PreparationRecipe?
    var offeredFilaments: [Filament] {
        inventory.filter { spool in spool.status == .available && (allowedFilamentIDs?.contains(spool.id) ?? true) }
    }
    /// Reçetede plakanın makaraları; reçetesiz sürümde plakanın yuva ayarlarına engelsiz uyan makaralar.
    private var allowedFilamentIDs: Set<String>? {
        if let required = requiredByPlate[plate] { return required }
        guard recipe == nil else { return nil }
        guard let sliced else { return [] }
        return Set(sliced.usedSlots(plate: plate).flatMap { sliced.matchingSpools(plate: plate, slot: $0, inventory: inventory).map(\.id) })
    }
    /// Reçetesiz sürümde plakanın her kullanılan yuvasına uyan bir makara yoksa gönderim durur.
    // İş kuralı: docs/memory-bank/filament-settings.md (FS-05).
    var filamentBlocker: String? {
        if recipe != nil, requiredByPlate[plate] != nil { return recipeTemperatureBlocker }
        guard recipe == nil, requiredByPlate[plate] == nil else { return nil }
        guard let sliced else { return slicedFailure ?? "Dosyanın filament ayarları okunamadı." }
        let blocking = sliced.findings(inventory: inventory).filter { $0.plate == plate }.blocking
        return blocking.isEmpty ? nil : blocking.map(\.message).joined(separator: "\n")
    }
    /// Makaranın aralığı hazırlıktan sonra değişmiş olabilir; plakanın sıcaklıkları reçetedeki makaraya ve A1 tavanına karşı yeniden denetlenir.
    // İş kuralı: docs/memory-bank/filament-settings.md (FS-07).
    private var recipeTemperatureBlocker: String? {
        guard let sliced, let recipe else { return slicedFailure ?? "Dosyanın filament ayarları okunamadı." }
        let blocking = sliced.usedSlots(plate: plate).flatMap { slot -> [FilamentFinding] in
            guard let id = recipe.assignments.first(where: { $0.slot == slot })?.filamentID,
                  let spool = inventory.first(where: { $0.id == id }) else { return [] }
            return sliced.temperatureFindings(plate: plate, slot: slot, spool: spool)
        }.blocking
        return blocking.isEmpty ? nil : blocking.map(\.message).joined(separator: "\n")
    }
    /// Gönderim sayfasında plakanın dosyadaki sıcaklıkları: yuva başına nozul, plaka için ilk katman tablası.
    var temperatureSummary: String? {
        guard let sliced else { return nil }
        let summary = sliced.plates.first { $0.number == plate }
        let nozzles = sliced.usedSlots(plate: plate).compactMap { slot -> String? in
            guard let value = summary?.nozzleTemperatures[slot] ?? (sliced.slots.indices.contains(slot - 1) ? sliced.slots[slot - 1].nozzle : nil) else { return nil }
            return "\(value) °C (yuva \(slot))"
        }
        var parts: [String] = []
        if !nozzles.isEmpty { parts.append("Nozul " + nozzles.joined(separator: ", ")) }
        if let bed = summary?.bedTemperature { parts.append("Tabla \(bed) °C") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
    /// Yazıcıya girilmiş harici makaranın türü ya da Studio kimliği plakanın hiçbir yuvasıyla tutmuyorsa açıklaması.
    // İş kuralı: docs/memory-bank/filament-settings.md (FS-06).
    var trayMismatch: String? {
        guard let sliced, let tray = app.monitor.data.vt_tray else { return nil }
        let id = tray.tray_info_idx ?? "", type = tray.tray_type ?? ""
        let used = sliced.usedSlots(plate: plate).compactMap { sliced.slots.indices.contains($0 - 1) ? sliced.slots[$0 - 1] : nil }
        guard !used.isEmpty, !(id.isEmpty && type.isEmpty) else { return nil }
        let matches = used.contains { slot in
            (id.isEmpty || slot.filamentID.isEmpty || id == slot.filamentID)
                && (type.isEmpty || slot.type.isEmpty || Filament.materialFamily(type) == Filament.materialFamily(slot.type))
        }
        guard !matches else { return nil }
        let printer = [tray.reportedName ?? type, id].filter { !$0.isEmpty }.joined(separator: " · ")
        let file = used.map { $0.filamentID.isEmpty ? $0.profile : "\($0.profile) · \($0.filamentID)" }.joined(separator: ", ")
        return "Yazıcıda tanımlı makara \(printer); dosya \(file) ile dilimlendi."
    }
    /// Plakanın dilimlendiği tabla plakası (`curr_bed_type`).
    var bedType: String? { sliced?.plates.first { $0.number == plate }?.bedType }
    /// Hazırlanan sürümde plakanın makaraları kullanılabilirse seçili gelir; takılı olduklarının teyidi yine kullanıcıdadır.
    private var preselectedFilamentIDs: Set<String> {
        guard let required = requiredByPlate[plate], required.isSubset(of: Set(offeredFilaments.map(\.id))) else { return [] }
        return required
    }
    var readinessConfirmed: Bool {
        (!requiresFileRetryAcknowledgement || fileRetryAcknowledged) && bedReady && filamentReady && !selectedFilamentIDs.isEmpty && (requiredByPlate[plate].map { $0 == selectedFilamentIDs } ?? true)
            && filamentBlocker == nil && (trayMismatch == nil || trayAcknowledged)
    }
    func selectPlate(_ number: Int) {
        guard sendRequest?.plates.contains(where: { $0.number == number }) == true else { return }
        plate = number
    }
    func toggleFilament(_ id: String) {
        if selectedFilamentIDs.contains(id) { selectedFilamentIDs.remove(id) } else { selectedFilamentIDs.insert(id) }
        filamentReady = false
    }
    /// Gönderim başarısızsa onay sayfasında gösterilir; sayfa açık kalır.
    @Published private(set) var sendFailure: String?
    @Published private(set) var working = false
    private var sendStarted = false
    @Published private(set) var changingLight = false
    @Published private(set) var confirmingStop = false
    private var subscriptions: [AnyCancellable] = []

    static let deletedVersionText = "Gönderilecek sürüm silindi; Yazdır sayfası kapatıldı."

    override init(app: AppModel, coordinator: (any Coordinator<AppRoute>)? = nil) {
        super.init(app: app, coordinator: coordinator)
        // Liste kayıtlar okunurken eksik gelebilir; yükleme bitince son liste yeniden denetlenir.
        app.data.$isLoaded.combineLatest(app.$versions).sink { [weak self] loaded, versions in
            if loaded { self?.closeIfDeleted(versions: versions) }
        }.store(in: &subscriptions)
    }

    // MARK: - Türetilmiş durum

    private var state: String? { app.monitor.data.gcode_state }
    private var isConnected: Bool { app.channel != nil && app.monitor.status == .connected }

    /// Gönderimi engelleyen ilk koşul; `nil` ise gönderilebilir.
    var sendBlocker: String? {
        if let blocker = printerBlocker { return blocker }
        guard !working, !app.busy else { return "Başka bir işlem sürüyor." }
        return nil
    }

    private var printerBlocker: String? {
        guard isConnected else { return "Yazıcı bağlı değil." }
        guard !app.monitor.stale else { return "Yazıcıdan güncel durum bekleniyor." }
        guard let state, JobState.sendable.contains(state) else { return "Yazıcı boşta değil; çalışan iş bitince gönderin." }
        guard !app.monitor.data.hasActiveError else { return "Yazıcıda aktif bir hata var; önce yazıcıda giderin." }
        return nil
    }

    var canSend: Bool { sendBlocker == nil }
    var canPause: Bool { isConnected && !working && state == "RUNNING" }
    var canResume: Bool { isConnected && !working && state == "PAUSE" }
    var canStop: Bool { isConnected && !working && JobState.stoppable.contains(state ?? "") }
    var selectedPlate: SlicedPlate? { sendRequest?.plates.first { $0.number == plate } }

    // MARK: - Gönderim

    /// Dilimlenmiş dosyanın özeti arşivle eşleşiyorsa plakaları okuyup onay sayfasını açar.
    func requestSend(_ version: ArchiveVersion, reprint: Reprint? = nil) async {
        if let blocker = sendBlocker { return show(error: blocker) }
        let id = version.id
        guard let plates = await app.perform({ try ThreeMF.plates($0.verifiedFile(id, sliced: true)) }) else { return }
        guard let first = plates.first else { return show(error: "Dilimlenmiş dosyada basılabilir plaka bulunamadı.") }
        let inventory = app.filaments
        guard let loaded = await app.perform({ store in
            var required: [Int: Set<String>] = [:]
            for plate in plates {
                if let ids = try store.requiredFilamentIDs(version: version, plate: plate.number, inventory: inventory) { required[plate.number] = ids }
            }
            let recipe = version.recipe
            let sliced: (SlicedFilaments?, String?)
            do { sliced = (try SlicedFilaments(path: try store.verifiedFile(id, sliced: true)), nil) } catch { sliced = (nil, ArchiveError.describe(error)) }
            return (recipe, required, sliced)
        }) else { return }
        self.inventory = inventory; recipe = loaded.0; requiredByPlate = loaded.1
        (sliced, slicedFailure) = loaded.2
        bedReady = false; filamentReady = false; fileRetryAcknowledged = false; trayAcknowledged = false
        let slicePlate = reprint?.slicePlate.flatMap { number in plates.contains { $0.number == number } ? number : nil }
        plate = slicePlate ?? first.number
        sendFailure = nil
        let request = SendRequest(version: version, plates: plates, reprint: reprint.map { .init(buildID: $0.buildID, plateTitle: $0.plateTitle, slicePlate: slicePlate) })
        sendStarted = false
        sendRequest = request
        self.plates = SendPlatesViewModel(version: version, plate: plate, app: app)
        coordinator?.show(.sheet(.sendToPrinter(request)))
    }

    /// Silme yolu ne olursa olsun kayıt listeden düşer ve sayfa kapanır; gönderim sürerken sürümü `confirmSend` denetler.
    // İş kuralı: docs/memory-bank/print-delivery.md (PD-06).
    private func closeIfDeleted(versions: [ArchiveVersion]) {
        guard !working, let id = sendRequest?.version.id, !versions.contains(where: { $0.id == id }) else { return }
        closeDeleted()
    }

    private func isDeleted(_ id: String) -> Bool { app.data.isLoaded && !app.versions.contains { $0.id == id } }

    private func closeDeleted() {
        sendRequest = nil
        plates = nil
        sendFailure = nil
        coordinator?.dismiss()
        show(error: Self.deletedVersionText)
    }

    // İş kuralı: docs/memory-bank/print-delivery.md (PD-05).
    func closePendingSend(versionID: String) throws {
        guard let request = sendRequest, request.version.id == versionID,
              coordinator?.isPresenting(.sheet(.sendToPrinter(request))) == true else {
            throw ArchiveError("Bu sürümün Yazdır sayfası açık değil.")
        }
        guard !working, !sendStarted, !JobState.stoppable.contains(state ?? "") else {
            throw ArchiveError("Gönderim başlamış veya yazıcıda etkin bir işlem var; Yazdır sayfası kapatılmadı.")
        }
        cancelSend(presentationID: request.presentationID)
    }

    /// Sheet kapanınca da çağrılır; gönderim sürerken sheet kapanmaz.
    func cancelSend(presentationID: UUID? = nil) {
        guard !working, let request = sendRequest,
              presentationID == nil || presentationID == request.presentationID else { return }
        sendRequest = nil
        plates = nil
        sendFailure = nil
        if coordinator?.isPresenting(.sheet(.sendToPrinter(request))) == true { coordinator?.dismiss() }
    }

    /// Özeti yeniden doğrular, gönderimi makaraları ayrılmış `sent` kaydı olarak kayıtlara yazar, dosyayı yükler ve `project_file`
    /// gönderir. Yükleme düşerse kayıt silinir; komut onaysız kalırsa kayıt durur, çünkü yazıcı işi başlatmış olabilir.
    func confirmSend() async {
        guard let request = sendRequest, !working else { return }
        // İş kuralı: docs/memory-bank/print-delivery.md (PD-06).
        guard !isDeleted(request.version.id) else { return closeDeleted() }
        if let blocker = sendBlocker { sendFailure = blocker; return }
        if let blocker = filamentBlocker { sendFailure = blocker; return }
        guard selectedFilamentIDs.isSubset(of: Set(offeredFilaments.map(\.id))) else { sendFailure = "Hazırlanan profildeki kullanılabilir makaraları seçin."; return }
        guard readinessConfirmed else { sendFailure = "Tabla hazırlığını, kullanılan makaraları ve takılı filamentleri teyit edin."; return }
        guard selectedPlate != nil else { sendFailure = "Geçerli bir plaka seçin."; return }
        guard let channel = app.channel else { return }
        let session = app.printerSession
        let filamentIDs = Array(selectedFilamentIDs).sorted()
        let version = request.version, id = version.id, name = version.printerFileName, serial = app.connectedSerial, plate = plate
        let inventory = app.filaments, jobs = app.data.jobs, builds = app.data.builds
        // İş kuralı: docs/memory-bank/print-builds.md (PB-01), kit reposunda.
        let intent: BuildIntent = request.reprint.map { .build($0.buildID) } ?? .automatic
        sendStarted = true
        working = true
        defer { working = false; sendPhase = ""; transfer = nil }
        sendFailure = nil
        let path: String
        var registered = false
        do {
            let reserved = try await app.archive { store in
                let path = try store.verifiedFile(id, sliced: true)
                try ThreeMF.validateA1Printer(path)
                return (path, try store.reserveSend(version: version, serial: serial, fileName: name, filamentIDs: filamentIDs, plate: plate,
                                                    inventory: inventory, jobs: jobs, builds: builds, intent: intent))
            }
            path = reserved.0
            registered = true
            try await app.data.write(jobs: [reserved.1.job], spools: reserved.1.filaments, builds: [reserved.1.build])
            guard app.printerSession == session, printerBlocker == nil else { throw ArchiveError("Yazıcı bağlantısı veya durumu değişti; gönderim iptal edildi.") }
            sendPhase = "Dosya yükleniyor"
            try await channel.upload(URL(fileURLWithPath: path), as: name, progress: startTransfer(of: path))
            sendPhase = "Yazıcıdaki dosya doğrulanıyor"
            let verificationDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("atolyem-send-check-" + UUID().uuidString)
            try FileManager.default.createDirectory(at: verificationDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            defer { try? FileManager.default.removeItem(at: verificationDirectory) }
            let remote = verificationDirectory.appendingPathComponent("remote.3mf")
            guard try await channel.download(["/" + name], to: remote, progress: startTransfer(of: path)) != nil else { throw ArchiveError("Yüklenen dosya yazıcıdan doğrulanamadı; baskı başlatılmadı.") }
            let verification = try await Task.detached { try PrinterFileVerification(local: URL(fileURLWithPath: path), remote: remote) }.value
            guard verification.matches else { throw ArchiveError("Yazıcıdaki dosya eksik veya farklı; baskı başlatılmadı.") }
            guard app.printerSession == session, printerBlocker == nil else { throw ArchiveError("Yazıcı bağlantısı veya durumu değişti; baskı başlatılmadı.") }
            _ = try await app.archive { try $0.verifiedFile(id, sliced: true) }
            guard app.printerSession == session, printerBlocker == nil else { throw ArchiveError("Yazıcı bağlantısı veya durumu değişti; baskı başlatılmadı.") }
        } catch {
            if registered { await releaseSend(serial: serial) }
            if isDeleted(id) { return closeDeleted() }
            sendFailure = Self.describe(error)
            return
        }
        // Yükleme sürerken silinen sürümün başlatma komutu gitmez; yazıcıya yüklenen dosya kalır, baskı başlamaz.
        guard !isDeleted(id) else {
            await releaseSend(serial: serial)
            return closeDeleted()
        }
        do {
            sendPhase = "Yazıcıdan başlangıç onayı bekleniyor"
            try await channel.send(.projectFile(fileName: name, plate: plate))
        } catch {
            if error as? PrinterError == .commandRejected { await releaseSend(serial: serial) }
            sendFailure = Self.describe(error)
            return
        }
        sendRequest = nil
        plates = nil
        coordinator?.dismiss()
        showToast(JobState.confirmation(.projectFile(fileName: name, plate: plate)))
    }

    /// Sayacı `path`'teki dosyanın boyutuyla sıfırlar; döndürülen kapanış kanalın bildirimlerini sayaca işler.
    private func startTransfer(of path: String) -> @Sendable (UInt64) -> Void {
        let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)??.uint64Value ?? 0
        transfer = TransferStatus(total: size)
        return { [weak self] bytes in Task { @MainActor in self?.transfer?.advance(to: bytes) } }
    }

    /// Rezervasyon düşer; `sent` kaydı kayıtlardan silinir, makaraları yeniden kullanılabilir olur.
    private func releaseSend(serial: String) async {
        guard let id = try? await app.archive({ try $0.cancelSend(serial: serial) }), let job = app.data.job(id) else { return }
        let remaining = app.data.jobs.filter { $0.id != id }
        do { try await app.data.write(spools: FilamentRules.release(job, inventory: app.filaments, jobs: remaining), deletingJobs: [id]) } catch {
            show(error: "Gönderim kaydı kayıtlardan kaldırılamadı; makaralar teyit bekliyor görünebilir: " + AppFailure.describe(error))
        }
    }

    func verifyStoredFile(_ version: ArchiveVersion) async -> String? {
        guard isConnected, !working, let channel = app.channel else { return "Yazıcıya bağlanıp süren işlemin bitmesini bekleyin." }
        let id = version.id
        guard let path = await app.perform({ try $0.verifiedFile(id, sliced: true) }) else { return nil }
        working = true
        defer { working = false }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("atolyem-verification-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let remote = directory.appendingPathComponent("remote.3mf")
            guard try await channel.download(["/" + version.printerFileName], to: remote) != nil else { return "Yazıcıda bu sürümün dosyası bulunamadı." }
            let result = try await Task.detached { try PrinterFileVerification(local: URL(fileURLWithPath: path), remote: remote) }.value
            return "SD karşılaştırması: \(result.matches ? "Aynı" : "FARKLI"). Yerel \(result.localBytes) bayt, yazıcı \(result.remoteBytes) bayt. SHA-256: \(result.localSHA256) / \(result.remoteSHA256)"
        } catch { return Self.describe(error) }
    }

    var lightOn: Bool? {
        guard isConnected, !app.monitor.stale else { return nil }
        switch app.monitor.data.chamberLight {
        case .on: return true
        case .off: return false
        case .unknown, nil: return nil
        }
    }

    func setLight(on: Bool) async {
        guard !changingLight, let lightOn, lightOn != on, let channel = app.channel else { return }
        let session = app.printerSession
        app.camera.lighting.manualChange()
        changingLight = true
        defer { changingLight = false }
        do {
            try await channel.send(.chamberLight(on: on))
        } catch {
            guard app.printerSession == session, !(error is CancellationError) else { return }
            show(error: Self.describe(error))
        }
    }

    // MARK: - Çalışan iş

    func pause() async {
        guard canPause else { return }
        await run(.pause)
    }

    func resume() async {
        guard canResume else { return }
        await run(.resume)
    }

    func requestStop() {
        guard canStop else { return }
        confirmingStop = true
    }

    func cancelStop() {
        confirmingStop = false
    }

    func confirmStop() async {
        guard confirmingStop else { return }
        confirmingStop = false
        guard canStop else { return }
        await run(.stop)
    }

    private func run(_ command: PrinterCommand) async {
        guard let channel = app.channel else { return show(error: PrinterError.notConnected.errorDescription ?? "") }
        working = true
        defer { working = false }
        do {
            try await channel.send(command)
            showToast(JobState.confirmation(command))
        } catch {
            show(error: Self.describe(error))
        }
    }

    static func describe(_ error: Error) -> String {
        (error as? PrinterError)?.errorDescription ?? ArchiveError.describe(error)
    }
}
