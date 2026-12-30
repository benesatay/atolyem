import Foundation
import AtolyemKit

@MainActor final class PreparationViewModel: ScreenModel {
    @Published var link = "" {
        didSet { if let id = ExternalLinks.makerWorldProfileID(in: link) { profileID = id } }
    }
    @Published var profileID = ""
    // Yalnız sürümün kaynağına yazılır; reçete yerel kalır, profil kimliği istenmez.
    @Published var modelLink = ""
    @Published var variantName = ""
    @Published var project = ""
    @Published var projectID = ""
    @Published var title = ""
    @Published var localFile: URL?
    @Published private(set) var source: PreparedSource?
    @Published private(set) var inventory: [Filament] = []
    @Published var selected: [Int: String] = [:]
    @Published var profiles: [Int: String] = [:]
    @Published private(set) var profileOptions: [String: [String]] = [:]
    /// Profil adı → miras zincirinden gelen `filament_id`.
    private var profileIDs: [String: String] = [:]
    /// Dilimlenen dosyanın makaralara göre uyarıları; engeller hazırlığı zaten durdurur.
    @Published private(set) var filamentWarnings: [String] = []
    @Published private(set) var working = false
    @Published private(set) var failure: String?
    @Published private(set) var prepared: ArchiveVersion?
    /// Dilimlenecek tek plaka; `nil` ise bütün plakalar.
    @Published var plate: Int?
    @Published private(set) var plates: [SlicedPlateSummary] = []
    /// Dilimlemede kullanılacak ayarlar; incelemede kaynağın gömülü değerleriyle (`source.settings`) başlar.
    @Published var settings = SliceSettings()
    /// Studio anahtar adıyla verilen işlem, filament, nesne ve yükseklik aralığı ayarları; formdaki ayarların üstüne yazılır.
    @Published var overrides = StudioOverrides()
    /// İndirilenler'de dosya bulunamadı; model sayfası açılıp indirildikten sonra yeniden aranır.
    @Published private(set) var awaitsDownload = false
    private var sourceArchiveRoot: String?
    private let serviceFactory: @Sendable () -> PreparationService
    private let slicer: (any PreparationSlicer)?
    private var service: PreparationService?
    private let control: PrintControlModel

    init(app: AppModel, control: PrintControlModel, serviceFactory: @escaping @Sendable () -> PreparationService = { PreparationService() }, slicer: (any PreparationSlicer)? = nil, coordinator: (any Coordinator<AppRoute>)? = nil) {
        self.control = control; self.serviceFactory = serviceFactory; self.slicer = slicer
        super.init(app: app, coordinator: coordinator)
    }
    var projects: [Project] { app.projects }
    func options(for slot: MaterialSlot) -> [Filament] {
        inventory.filter { $0.status == .available && $0.materialFamily == Filament.materialFamily(slot.material) }
    }
    func profileNames(for slot: MaterialSlot) -> [String] { profileNames(for: slot, filamentID: selected[slot.id]) }
    func profileNames(for slot: MaterialSlot, filamentID: String?) -> [String] {
        guard let spool = inventory.first(where: { $0.id == filamentID }) else { return [] }
        return (profileOptions[slot.material] ?? []).filter { SlicedFilaments.profileMatches(name: $0, filamentID: profileIDs[$0] ?? "", filament: spool) }
    }
    func selectFilament(_ id: String, slot: MaterialSlot) {
        selected[slot.id] = id
        profiles[slot.id] = profileNames(for: slot).first ?? ""
    }
    /// Seçilebilen plaka numaraları; plaka bilgisi olmayan dosyada Studio'nun tek plakası (1).
    var plateNumbers: [Int] { source.map { $0.plates.isEmpty ? [1] : $0.plates.map(\.number) } ?? [] }
    /// Ada göre plaka; ad boşsa ya da birden çok plakada geçiyorsa bulunmaz.
    func plateNumber(named name: String) -> Int? {
        let matches = (source?.plates ?? []).filter { !name.isEmpty && $0.name == name }
        return matches.count == 1 ? matches[0].number : nil
    }
    var modelPage: URL? { ExternalLinks.makerWorldModel(link) }
    func openModelPage() { if let modelPage { open(modelPage) } }
    /// Değiştirilen ayarlar; boşsa Studio 3MF'in gömülü ayarlarıyla dilimler.
    var changedSettings: Set<String> { source.map { Set(settings.changes(from: $0.settings).keys) } ?? [] }
    func inspect() async {
        guard !working, source == nil else { return }
        working = true; failure = nil; awaitsDownload = false
        defer { working = false }
        do {
            let factory = serviceFactory
            let service = await Task.detached { factory() }.value
            self.service = service
            let source = try await service.source(link: link, profileID: profileID, local: localFile)
            do {
                sourceArchiveRoot = try await app.archive { $0.root }
                inventory = app.filaments
            }
            catch { try? FileManager.default.removeItem(at: source.directory); throw error }
            self.source = source
            settings = source.settings
            let materials = Set(source.slots.map(\.material))
            (profileOptions, profileIDs) = await Task.detached {
                let options = Dictionary(uniqueKeysWithValues: materials.map { material in
                    (material, service.resolver.names.filter { (try? service.resolver.resolved(name: $0, material: material)) != nil })
                })
                let ids = Dictionary(Set(options.values.joined()).compactMap { name in service.resolver.filamentID(name: name).map { (name, $0) } }) { first, _ in first }
                return (options, ids)
            }.value
        } catch let missing as PreparationFailure {
            awaitsDownload = missing == .notDownloaded
            failure = missing.message
        } catch { failure = ArchiveError.describe(error) }
    }
    private(set) var supportInterface: [SupportInterfaceMeasurement]?

    func withTrial<Result>(_ run: (PreparationViewModel) async throws -> Result) async throws -> Result {
        guard !working, let source else { throw ArchiveError(Feedback.busyText) }
        working = true
        defer { working = false }
        let directory = source.directory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let trial = PreparationViewModel(app: app, control: control, serviceFactory: serviceFactory, slicer: slicer)
        trial.source = PreparedSource(directory: directory, source: source.source, fileName: source.fileName,
                                      slots: source.slots, plates: source.plates, objects: source.objects,
                                      sha256: source.sha256, info: source.info, settings: source.settings)
        trial.service = service
        trial.sourceArchiveRoot = sourceArchiveRoot
        trial.inventory = inventory
        trial.profileOptions = profileOptions
        trial.profileIDs = profileIDs
        trial.link = link
        trial.profileID = profileID
        trial.settings = source.settings
        return try await run(trial)
    }

    func prepare(dryRun: Bool = false, supportSplitZ: Float? = nil) async {
        guard !working, let source, let service, let archiveRoot = sourceArchiveRoot else { return }
        working = true; failure = nil
        defer { working = false }
        do {
            try app.data.ready()
            let versions = app.versions
            guard try await app.archive({ $0.root }) == archiveRoot else { throw ArchiveError("Arşiv değişti; hazırlığı yeniden açın.") }
            let inventory = app.filaments
            let assignments = source.slots.map { MaterialAssignment(slot: $0.id, filamentID: selected[$0.id] ?? "", profileName: profiles[$0.id] ?? "") }
            let changed = !settings.changes(from: source.settings).isEmpty || !overrides.isEmpty
            try settings.validate()
            try overrides.validateForPreparation()
            if let plate, !plateNumbers.contains(plate) { throw ArchiveError("Kaynakta Plaka \(plate) yok.") }
            let modelLink = self.modelLink.trimmingCharacters(in: .whitespacesAndNewlines)
            if !modelLink.isEmpty {
                guard ExternalLinks.makerWorldModelID(modelLink) != nil else { throw ArchiveError("Model bağlantısı bir MakerWorld model sayfası olmalı.") }
            }
            let local = link.isEmpty
            let recipe = PreparationRecipe(source: local ? "" : link, profileID: local ? "" : profileID, assignments: assignments,
                                           settings: changed ? settings : nil,
                                           processName: changed ? Preparation.processName(source: source.source.path) : nil, plate: plate,
                                           overrides: overrides.isEmpty ? nil : overrides)
            try Preparation.validateAssignments(slots: source.slots, assignments: assignments, inventory: inventory)
            // İş kuralı: docs/memory-bank/print-builds.md (PB-09).
            let newProject = project.isEmpty ? (id: projectID, title: title) : nil
            if let newProject, newProject.id.isEmpty || app.projects.contains(where: { $0.id == newProject.id }) {
                throw ArchiveError("Yeni proje kimliği boş ya da başka bir projede kullanılıyor.")
            }
            let target = newProject?.id ?? project
            let output = try await service.prepare(source, recipe: recipe, inventory: inventory, slicer: slicer)
            let path = output.path, variant = variant(plate: plate), versionSource = recipe.isLocal && !modelLink.isEmpty ? modelLink : nil
            let spools = Dictionary(assignments.compactMap { assignment in inventory.first { $0.id == assignment.filamentID }.map { (assignment.slot, $0) } }) { first, _ in first }
            let sliced = try await Task.detached { try SlicedFilaments(path: path) }.value
            let warnings = sliced.findings(assignments: spools).warnings.map(\.message)
            if dryRun {
                if let supportSplitZ {
                    supportInterface = try await Task.detached {
                        try sliced.plates.map { try SupportInterfaceMeasurement(path: path, plate: $0.number, splitZ: supportSplitZ) }
                    }.value
                }
                guard try await app.archive({ $0.root }) == archiveRoot else { throw ArchiveError("Arşiv değişti; hazırlığı yeniden açın.") }
                plates = sliced.plates
                filamentWarnings = warnings
                return
            }
            let saved = try await app.archive { store in
                guard store.root == archiveRoot else { throw ArchiveError("Arşiv değişti; hazırlığı yeniden açın.") }
                let profileFiles = source.slots.map { source.directory.appendingPathComponent("filament_\($0.id).json") }
                let process = source.directory.appendingPathComponent("process.json")
                let importVersion = { (project: String) in
                    try store.importPreparedVersion(project: project, variant: variant, slicedPath: path, source: versionSource,
                        recipe: recipe, profiles: profileFiles, machine: source.directory.appendingPathComponent("A1.json"),
                        process: changed ? process : nil, versions: versions)
                }
                guard let newProject else { return (project: Project?.none, version: try importVersion(target)) }
                let created = try store.createProject(id: newProject.id, title: newProject.title) { try importVersion($0.id) }
                return (project: Project?.some(created.project), version: created.result)
            }
            if let created = saved.project {
                try await app.write(newProject: created, version: saved.version)
            } else {
                try await app.data.write(versions: [saved.version])
            }
            let version = saved.version
            project = target
            plates = sliced.plates
            filamentWarnings = warnings
            prepared = version
            await app.refresh()
        } catch {
            failure = ArchiveError.describe(error)
        }
    }
    /// Tek plaka hazırlanınca sürüm plakanın adını taşır; aynı dosyanın plakaları ayrı sürüm dizisi olur.
    private func variant(plate: Int?) -> String {
        let chosen = ProjectName.slug(variantName, limit: 64)
        if !chosen.isEmpty { return chosen }
        guard let plate else { return "a1" }
        let name = ProjectName.slug(source?.plates.first { $0.number == plate }?.name ?? "", limit: 64)
        return name.isEmpty ? "plaka_\(plate)" : name
    }
    /// Ajanın dosyadan eklediği sürüm formda gösterilir: kaynak, proje, sürüm adı ve varsa reçetenin bağlantısı ile profil kimliği.
    func display(_ version: ArchiveVersion) async {
        guard !working else { return }
        reset()
        project = version.project; variantName = version.variant
        if let recipe = version.recipe, !recipe.isLocal { link = recipe.source; profileID = recipe.profileID; plate = recipe.plate }
        else if ExternalLinks.makerWorldModelID(version.source) != nil { modelLink = version.source }
        prepared = version
        plates = (try? await app.archive { try ThreeMF.plateSummaries($0.verifiedFile(version.id, sliced: true)) }) ?? []
    }
    func changeFilament(for version: ArchiveVersion) async {
        guard !working, source == nil, prepared == nil, link.isEmpty, localFile == nil,
              project.isEmpty, projectID.isEmpty, title.isEmpty, variantName.isEmpty, modelLink.isEmpty, profileID.isEmpty else {
            show(error: "Önce Hazırlık ekranındaki çalışmayı tamamla veya sıfırla.")
            return
        }
        project = version.project
        variantName = version.variant
        plate = version.recipe?.plate
        coordinator?.show(.tab(.preparation))
        if let recipe = version.recipe, !recipe.isLocal {
            link = recipe.source
            profileID = recipe.profileID
        } else {
            modelLink = version.source
            working = true
            let path = try? await app.archive { store -> String? in
                let file = try store.verifiedFile(version.id)
                guard try ThreeMF.modelScene(file).plates.contains(where: { !$0.parts.isEmpty }) else { return nil }
                return file
            }
            working = false
            guard let path else {
                failure = "Filamenti değiştirmek için özgün modelin 3MF dosyasını seç. Dilimlenmiş dosya tek başına yeterli değil."
                return
            }
            localFile = URL(fileURLWithPath: path)
        }
        await inspect()
        if source != nil, let recipe = version.recipe {
            if let saved = recipe.settings { settings = saved }
            if var saved = recipe.overrides {
                saved.filaments = []
                overrides = saved
            }
        }
    }

    func send() async { if let prepared { await control.requestSend(prepared) } }
    func reset() {
        guard !working else { return }
        if let source { try? FileManager.default.removeItem(at: source.directory) }
        link = ""; profileID = ""; modelLink = ""; variantName = ""; project = ""; projectID = ""; title = ""
        sourceArchiveRoot = nil; source = nil; prepared = nil; service = nil; selected = [:]; profiles = [:]; failure = nil; plates = []; plate = nil; localFile = nil
        filamentWarnings = []; profileIDs = [:]
        settings = SliceSettings(); overrides = StudioOverrides(); awaitsDownload = false
    }
}
