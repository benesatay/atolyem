import Foundation
import AtolyemKit

// Mac'e özgü dosya hazırlama servisi. Yazıcı kanalı, erişim kodu veya komut servisi taşımaz.
struct PreparationService: Sendable {
    let finder: DownloadedModelFinder
    let resolver: FilamentProfileResolver
    init(finder: DownloadedModelFinder = DownloadedModelFinder(), resolver: FilamentProfileResolver? = nil) {
        self.finder = finder
        self.resolver = resolver ?? FilamentProfileResolver(directories: [
            ExternalLinks.bambuStudio.appendingPathComponent("Contents/Resources/profiles/BBL/filament"),
            ExternalLinks.bambuStudio.appendingPathComponent("Contents/Resources/profiles/BBL/machine"),
            ExternalLinks.bambuStudio.appendingPathComponent("Contents/Resources/profiles/BBL/process"),
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/BambuStudio/user")
        ])
    }
    /// Elle seçilmiş dosya yoksa İndirilenler'de bağlantıdaki modelin 3MF'i aranır. Bağlantı boşsa seçilen dosya
    /// bağlantısız (yerel) kaynaktır; bağlantı verilmişse dosyadaki model numarası onunla eşleşmelidir.
    func source(link: String, profileID: String, local: URL?) async throws -> PreparedSource {
        let file: URL, modelID: String?
        if let local, link.isEmpty {
            file = local; modelID = nil
        } else {
            _ = try Preparation.validateLink(link, profileID: profileID)
            guard let id = ExternalLinks.makerWorldModelID(link) else { throw ArchiveError("Bağlantıda model numarası yok.") }
            guard let found = local ?? finder.find(modelID: id) else { throw PreparationFailure.notDownloaded }
            file = found; modelID = id
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("atolyem-preparation-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let target = directory.appendingPathComponent("source.3mf")
        do {
            let accessed = file.startAccessingSecurityScopedResource()
            defer { if accessed { file.stopAccessingSecurityScopedResource() } }
            try FileManager.default.copyItem(at: file, to: target)
            let sha = try ThreeMF.validate(target.path)
            let slots = try Preparation.slots(source: target.path)
            let info = try ThreeMF.printInfo(target.path)
            if let modelID, !info.makerWorldModelIDs.isEmpty, !info.makerWorldModelIDs.contains(modelID) {
                throw ArchiveError("Dosyadaki model numarası bağlantıyla eşleşmiyor.")
            }
            return PreparedSource(directory: directory, source: target, fileName: file.lastPathComponent, slots: slots, plates: try ThreeMF.sourcePlates(target.path),
                                  objects: try ThreeMF.sourceObjects(target.path), sha256: sha,
                                  info: info, settings: try SliceSettings.embedded(in: target.path))
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }
    func prepare(_ source: PreparedSource, recipe: PreparationRecipe, inventory: [Filament], slicer: (any PreparationSlicer)? = nil) async throws -> URL {
        guard try ThreeMF.validate(source.source.path) == source.sha256 else { throw ArchiveError("İncelenen kaynak değişti; dosyayı yeniden seçin.") }
        try Preparation.validateAssignments(slots: source.slots, assignments: recipe.assignments, inventory: inventory)
        let overrides = recipe.overrides ?? StudioOverrides()
        var profiles: [URL] = [], filamentKeys: [Int: Set<String>] = [:]
        for slot in source.slots {
            let assignment = recipe.assignments.first { $0.slot == slot.id }!
            let data = try resolver.resolved(name: assignment.profileName, material: slot.material)
            // İş kuralı: docs/memory-bank/filament-settings.md (FS-01).
            if let spool = inventory.first(where: { $0.id == assignment.filamentID }),
               !SlicedFilaments.profileMatches(name: assignment.profileName, filamentID: resolver.filamentID(name: assignment.profileName) ?? "", filament: spool) {
                throw ArchiveError("\(assignment.profileName) profilinin filament kimliği \(spool.brand) \(spool.material) makarasınınkiyle (\(spool.profile)) aynı değil.")
            }
            filamentKeys[slot.id] = try Self.keys(data)
            let url = source.directory.appendingPathComponent("filament_\(slot.id).json")
            try StudioOverrides.filamentProfile(data, values: overrides.filaments.first { $0.slot == slot.id }?.values ?? [:]).write(to: url, options: .atomic)
            profiles.append(url)
        }
        let machine = source.directory.appendingPathComponent("A1.json")
        let machineData = try resolver.machine()
        try machineData.write(to: machine, options: .atomic)
        let process = try processProfile(source, recipe: recipe, machineKeys: try Self.keys(machineData), filamentKeys: filamentKeys)
        let input = try modelInput(source, overrides: overrides, process: process)
        let output = try await Preparation.run(source: input.url, slots: source.slots, recipe: recipe, inventory: inventory,
                                               profiles: profiles, process: process, directory: source.directory.appendingPathComponent("slice_" + UUID().uuidString),
                                               slicer: slicer ?? StudioSlicer(machineProfile: machine), expectedSourceSHA256: input.sha256)
        let filaments = Dictionary(overrides.filaments.map { ($0.slot, Set($0.values.keys)) }) { first, _ in first }
        try A1OutputMetadata.markDifferences(output, system: try resolver.process(preferring: recipe.processName).settings, filaments: filaments,
                                             runner: StudioProcessRun())
        return output
    }

    /// Ayar değişmese de işlem profili yazılır; profil verilmezse Studio olmayan varsayılan dosyayı arar. Kaynağın gömülü değerleri korunur,
    /// `overrides.process` formdaki ayarların üstüne yazılır.
    func processProfile(_ source: PreparedSource, recipe: PreparationRecipe, machineKeys: Set<String>, filamentKeys: [Int: Set<String>]) throws -> URL {
        let config = try Preparation.projectSettings(source: source.source.path)
        let system = try resolver.process(preferring: recipe.processName)
        var changes = recipe.settings?.changes(from: source.settings) ?? [:]
        if let overrides = recipe.overrides {
            try overrides.validate(processKeys: Set(config.keys).union(system.settings.keys), machineKeys: machineKeys, filamentKeys: filamentKeys,
                                   objectIDs: Set(source.objects.map(\.id)))
            changes.merge(overrides.process) { _, override in override }
        }
        let data = try Preparation.processProfile(system: system.settings, source: config, changes: changes)
        let url = source.directory.appendingPathComponent("process.json")
        try data.write(to: url, options: .atomic)
        return url
    }

    /// Nesne ve yükseklik aralığı ayarı yoksa kaynağın kendisi; varsa nesne ayarları yazılmış kopyası. Kaynak dosya değişmez.
    func modelInput(_ source: PreparedSource, overrides: StudioOverrides, process: URL) throws -> (url: URL, sha256: String) {
        guard overrides.editsModel else { return (source.source, source.sha256) }
        let stage = source.directory.appendingPathComponent("model-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: stage) }
        try FileManager.default.createDirectory(at: stage.appendingPathComponent("Metadata"), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        var entries: [String] = []
        if !overrides.objects.isEmpty {
            guard let settings = try ThreeMF.modelSettings(source.source.path) else { throw ArchiveError("Kaynakta nesne ayarları dosyası yok.") }
            try ModelSettingsEditor.applying(overrides.objects, to: settings).write(to: stage.appendingPathComponent("Metadata/model_settings.config"))
            entries.append("Metadata/model_settings.config")
        }
        if !overrides.heightRanges.isEmpty {
            guard try !ThreeMF.hasLayerRanges(source.source.path) else { throw ArchiveError("Kaynakta Studio'da verilmiş yükseklik aralıkları var; üstüne yazılmaz.") }
            let order = try ThreeMF.buildOrder(source.source.path)
            let index = Dictionary(order.enumerated().map { ($0.element, $0.offset + 1) }) { first, _ in first }
            let processJSON = try JSONSerialization.jsonObject(with: Data(contentsOf: process)) as? [String: Any]
            let global = processJSON?["layer_height"] as? String
            var heights: [Int: String] = [:]
            for object in source.objects {
                heights[object.id] = overrides.objects.first { $0.object == object.id }?.values["layer_height"] ?? object.settings["layer_height"] ?? global
            }
            try ModelSettingsEditor.layerRanges(overrides.heightRanges, objectIndex: index, layerHeights: heights)
                .write(to: stage.appendingPathComponent("Metadata/layer_config_ranges.xml"))
            entries.append("Metadata/layer_config_ranges.xml")
        }
        let edited = source.directory.appendingPathComponent("source_edited_" + UUID().uuidString + ".3mf")
        try FileManager.default.copyItem(at: source.source, to: edited)
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zip.arguments = ["-q", edited.path] + entries
        zip.currentDirectoryURL = stage
        try StudioProcessRun().run(zip, timeout: 60)
        return (edited, try ThreeMF.validate(edited.path))
    }

    private static func keys(_ profile: Data) throws -> Set<String> {
        guard let json = try JSONSerialization.jsonObject(with: profile) as? [String: Any] else { throw ArchiveError("Profil okunamadı.") }
        return Set(json.keys)
    }
}
