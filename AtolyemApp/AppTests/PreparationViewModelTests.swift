import XCTest
@testable import Atolyem
import AtolyemKit

@MainActor final class PreparationViewModelTests: XCTestCase {
    /// Geçici İndirilenler klasörü; istenirse bağlantıdaki modelin (746690) 3MF'ini taşır.
    private func downloads(withModel: Bool = true) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        if withModel { try FileManager.default.copyItem(atPath: Fixture.file("preparation_746690.3mf"), toPath: directory.appendingPathComponent("Cable_Organizer.3mf").path) }
        return directory
    }
    func testMockLinkThroughMultiPlateArchiveUsesLocalProfilesAndNeverNeedsPrinter() async throws {
        let test = TestApp(); defer { test.tearDown() }
        try await test.startArchive()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try PreparationProfiles.write(root, [("Porima Smart PLA", "PLA"), ("eSUN PETG", "PETG")])
        let service = PreparationService(finder: DownloadedModelFinder(directory: try downloads()), resolver: FilamentProfileResolver(directories: [root]))
        let app = test.model
        let pla = try test.addFilament(brand: "Porima", material: "Smart PLA", color: "Siyah", hex: "000000")
        let petg = try test.addFilament(brand: "eSUN", material: "PETG", color: "", hex: "")
        let control = PrintControlModel(app: app)
        let slicer = MockPreparationSlicer()
        let model = PreparationViewModel(app: app, control: control, serviceFactory: { service }, slicer: slicer)
        model.link = "https://makerworld.com/en/models/746690"; model.profileID = "679824"; model.project = "test"
        await model.inspect()
        XCTAssertNil(model.failure)
        XCTAssertEqual(model.source?.fileName, "Cable_Organizer.3mf")
        XCTAssertEqual(model.source?.info.title, "Mock kablo")
        XCTAssertTrue(model.source?.info.description.contains("Önerilen: 3 duvar") == true)
        XCTAssertEqual(model.settings.wallLoops, 4)
        XCTAssertTrue(model.changedSettings.isEmpty)
        let slots = try XCTUnwrap(model.source?.slots)
        XCTAssertEqual(model.options(for: slots[0]).map(\.id), [pla.id])
        model.selectFilament(pla.id, slot: slots[0]); model.selectFilament(petg.id, slot: slots[1])
        XCTAssertEqual(model.profiles[1], "Porima Smart PLA")
        await model.prepare()
        XCTAssertNil(model.failure)
        let version = try XCTUnwrap(model.prepared)
        XCTAssertEqual(model.plates.map(\.number), [1,2])
        XCTAssertEqual(version.label, "a1 · V1")
        let recipe = version.recipe
        XCTAssertEqual(recipe?.assignments.map(\.filamentID), [pla.id,petg.id])
        XCTAssertNil(recipe?.settings)
        // Ayar değişmese de Studio'ya işlem profili verilir (yoksa olmayan varsayılan dosyayı arar); kaynağın gömülü ayarı korunur.
        let sliced = await slicer.processes.values
        let processFile = try XCTUnwrap(try XCTUnwrap(sliced.first))
        let processJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: processFile)) as? [String: Any])
        XCTAssertEqual(processJSON["wall_loops"] as? String, "4")
        XCTAssertEqual(processJSON["from"] as? String, "system")
        let files = try await app.archive { try $0.files(version.id) }
        let archivedProfile = URL(fileURLWithPath: try XCTUnwrap(files).sliced).deletingLastPathComponent().appendingPathComponent("preparation/filament_1.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: archivedProfile.path))
        XCTAssertNil(app.channel)
        let preparedSource = try XCTUnwrap(model.source), savedRecipe = try XCTUnwrap(recipe)
        let firstRetry = try await service.prepare(preparedSource, recipe: savedRecipe, inventory: [pla,petg], slicer: slicer)
        let secondRetry = try await service.prepare(preparedSource, recipe: savedRecipe, inventory: [pla,petg], slicer: slicer)
        XCTAssertNotEqual(firstRetry.deletingLastPathComponent(), secondRetry.deletingLastPathComponent())
        model.reset()
        XCTAssertNil(model.source)
    }
    /// docs/memory-bank/filament-settings.md (FS-01 – FS-03): Smart PLA makarasına Generic PLA, PETG ya da başka kimlikli profil
    /// atanamaz; üretici aralığı dışında dilimlenen dosya arşive girmez.
    func testSmartPLASpoolRefusesGenericPLAAndPETGProfilesAndOutOfRangeTemperatures() async throws {
        let test = TestApp(); defer { test.tearDown() }
        try await test.startArchive()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try PreparationProfiles.write(root, [])
        for (name, material, id, nozzle) in [("Porima Smart PLA @BBL A1", "PLA", "GFL99", 230), ("Generic PLA @BBL A1", "PLA", "GFL99", 220),
                                             ("Generic PETG @BBL A1", "PETG", "GFG99", 250), ("Porima PETG @BBL A1", "PETG", "GFG99", 250)] {
            try PreparationProfiles.writeFilament(root, name: name, material: material, id: id, nozzle: nozzle)
        }
        let service = PreparationService(finder: DownloadedModelFinder(directory: try downloads(withModel: false)), resolver: FilamentProfileResolver(directories: [root]))
        let app = test.model
        let limits = FilamentLimits(nozzleMin: 210, nozzleMax: 240, bedMin: 0, bedMax: 60)
        let smart = try test.addFilament(brand: "Porima", material: "Smart PLA", color: "", hex: "", profile: "GFL99", limits: limits)
        let petg = try test.addFilament(brand: "Porima", material: "PETG", color: "", hex: "", profile: "GFG99", limits: FilamentLimits(nozzleMin: 240, nozzleMax: 260, bedMin: 60, bedMax: 80))
        let model = PreparationViewModel(app: app, control: PrintControlModel(app: app), serviceFactory: { service }, slicer: MockPreparationSlicer(fixture: "single-plate.gcode.3mf"))
        model.localFile = URL(fileURLWithPath: Fixture.file("preparation-plates.3mf")); model.project = "test"; model.plate = 3
        await model.inspect()
        let slots = try XCTUnwrap(model.source?.slots)
        model.selectFilament(smart.id, slot: slots[0]); model.selectFilament(petg.id, slot: slots[1])
        XCTAssertEqual(model.profileNames(for: slots[0]), ["Porima Smart PLA @BBL A1"])
        for wrong in ["Generic PLA @BBL A1", "Generic PETG @BBL A1"] {
            model.profiles[1] = wrong
            await model.prepare()
            XCTAssertEqual(model.failure, "Yuva 1 için eldeki uygun PLA makarasını seçin.", wrong)
            XCTAssertNil(model.prepared)
        }
        // Adı tutan ama başka profilden türeyen kullanıcı profili seçeneklerde yoktur, elle verilirse reddedilir.
        try PreparationProfiles.writeFilament(root, name: "Porima Smart PLA @BBL A1", material: "PLA", id: "GFL96")
        model.profiles[1] = "Porima Smart PLA @BBL A1"
        await model.prepare()
        XCTAssertEqual(model.failure, "Porima Smart PLA @BBL A1 profilinin filament kimliği Porima Smart PLA makarasınınkiyle (GFL99) aynı değil.")
        try PreparationProfiles.writeFilament(root, name: "Porima Smart PLA @BBL A1", material: "PLA", id: "GFL99", nozzle: 250)
        await model.prepare()
        XCTAssertEqual(model.failure, "Plaka 3, yuva 1: ilk katman nozulu 250 °C, Porima Smart PLA için üretici aralığı 210–240 °C.")
        XCTAssertNil(model.prepared)
        try PreparationProfiles.writeFilament(root, name: "Porima Smart PLA @BBL A1", material: "PLA", id: "GFL99", nozzle: 230)
        await model.prepare()
        XCTAssertNil(model.failure)
        XCTAssertNotNil(model.prepared)
        XCTAssertEqual(model.plates.first?.bedType, "Textured PEI Plate")
        XCTAssertEqual(model.filamentWarnings, [])
        XCTAssertEqual(app.versions.count, 1, "reddedilen hazırlıklar sürüm kaydı yazmaz")
        XCTAssertEqual(test.store.documents[ArchiveVersion.collection]?.count, 1)
    }
    func testChangedSettingsReachStudioOnTopOfEmbeddedValuesAndAreArchived() async throws {
        let test = TestApp(); defer { test.tearDown() }
        try await test.startArchive()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try PreparationProfiles.write(root, [("Porima PLA", "PLA"), ("Porima PETG", "PETG")])
        let app = test.model
        let pla = try test.addFilament(brand: "Porima", material: "PLA", color: "Siyah", hex: "")
        let petg = try test.addFilament(brand: "Porima", material: "PETG", color: "Mavi", hex: "")
        let slicer = MockPreparationSlicer()
        let service = PreparationService(finder: DownloadedModelFinder(directory: try downloads()), resolver: FilamentProfileResolver(directories: [root]))
        let model = PreparationViewModel(app: app, control: PrintControlModel(app: app), serviceFactory: { service }, slicer: slicer)
        model.link = "https://makerworld.com/en/models/746690#profileId-679824"; model.project = "test"
        await model.inspect()
        let slots = try XCTUnwrap(model.source?.slots)
        model.selectFilament(pla.id, slot: slots[0]); model.selectFilament(petg.id, slot: slots[1])
        model.settings.support = true
        XCTAssertEqual(model.changedSettings, ["enable_support"])
        model.settings.seamSlope = .external
        await model.prepare()
        XCTAssertNil(model.failure)
        let passed = await slicer.processes.values
        let process = try XCTUnwrap(passed.first ?? nil)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: process)) as? [String: Any])
        XCTAssertEqual(json["enable_support"] as? String, "1")
        // Studio process'teki dikiş eğimini filament ayarı ezilmeden uygulamaz.
        XCTAssertEqual(json["seam_slope_type"] as? String, "external")
        XCTAssertEqual(json["override_filament_scarf_seam_setting"] as? String, "1")
        XCTAssertEqual(json["wall_loops"] as? String, "4", "Değiştirilmeyen ayar 3MF'teki gibi kalmalı")
        XCTAssertEqual(json["from"] as? String, "system")
        let version = try XCTUnwrap(model.prepared)
        let recipe = version.recipe
        XCTAssertEqual(recipe?.settings?.support, true)
        XCTAssertTrue(version.note.contains("destekli"))
        let files = try await app.archive { try $0.files(version.id) }
        let archived = URL(fileURLWithPath: try XCTUnwrap(files).sliced).deletingLastPathComponent().appendingPathComponent("preparation/process.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: archived.path))
        // Listelenmeyen ayar Studio'da açılınca sistem profilinin değerine döner; Studio'nun kendi girdisi korunur.
        let sliced = try Preparation.projectSettings(source: try XCTUnwrap(files).sliced)
        XCTAssertEqual(sliced[StudioDifferences.key] as? [String], ["enable_prime_tower;enable_support;wall_loops", "", "", ""])
        model.reset()
    }
    func testLocalFileWithoutLinkSlicesOnlyTheChosenPlateAndSummarisesIt() async throws {
        let test = TestApp(); defer { test.tearDown() }
        try await test.startArchive()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try PreparationProfiles.write(root, [("Porima PLA", "PLA"), ("Porima PETG", "PETG")])
        let app = test.model
        let pla = try test.addFilament(brand: "Porima", material: "PLA", color: "Siyah", hex: "")
        let petg = try test.addFilament(brand: "Porima", material: "PETG", color: "Mavi", hex: "")
        let slicer = MockPreparationSlicer(fixture: "single-plate.gcode.3mf")
        let service = PreparationService(finder: DownloadedModelFinder(directory: try downloads(withModel: false)), resolver: FilamentProfileResolver(directories: [root]))
        let model = PreparationViewModel(app: app, control: PrintControlModel(app: app), serviceFactory: { service }, slicer: slicer)
        model.localFile = URL(fileURLWithPath: Fixture.file("preparation-plates.3mf")); model.project = "test"
        await model.inspect()
        XCTAssertNil(model.failure)
        XCTAssertEqual(model.plateNumbers, [1, 2, 3])
        XCTAssertEqual(model.plateNumber(named: "Smart_govde_02"), 3)
        XCTAssertNil(model.plateNumber(named: "yok"))
        let slots = try XCTUnwrap(model.source?.slots)
        model.selectFilament(pla.id, slot: slots[0]); model.selectFilament(petg.id, slot: slots[1])
        model.plate = 3
        await model.prepare()
        XCTAssertNil(model.failure)
        let version = try XCTUnwrap(model.prepared)
        let sliced = await slicer.plates.values
        XCTAssertEqual(sliced, [3])
        XCTAssertEqual(model.plates, [SlicedPlateSummary(number: 3, name: "Smart_govde_02", seconds: 13824, grams: 80.57, layerHeight: 0.2,
                                                         nozzleTemperatures: [1: 230], bedType: "Textured PEI Plate", bedTemperature: 55, printerModel: "N2S")])
        let recipe = version.recipe
        XCTAssertEqual(recipe?.isLocal, true)
        XCTAssertEqual(recipe?.plate, 3)
        XCTAssertEqual(version.source, "")
        XCTAssertEqual(version.label, "smart_govde_02 · V1")
        let stored = try await app.archive { try $0.files(version.id) }
        let files = try XCTUnwrap(stored)
        XCTAssertEqual(files.path, files.sliced, "kaynak model arşive kopyalanmaz")
        XCTAssertEqual(files.sha, files.sliced_sha)
        model.reset()
        XCTAssertNil(model.plate)
        XCTAssertEqual([model.modelLink, model.variantName], ["", ""])
    }
    func testLocalFileRecordsTheGivenModelLinkAndVariantName() async throws {
        let test = TestApp(); defer { test.tearDown() }
        try await test.startArchive()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try PreparationProfiles.write(root, [("Porima PLA", "PLA"), ("Porima PETG", "PETG")])
        let app = test.model
        let pla = try test.addFilament(brand: "Porima", material: "PLA", color: "Siyah", hex: "")
        let petg = try test.addFilament(brand: "Porima", material: "PETG", color: "Mavi", hex: "")
        let service = PreparationService(finder: DownloadedModelFinder(directory: try downloads(withModel: false)), resolver: FilamentProfileResolver(directories: [root]))
        let model = PreparationViewModel(app: app, control: PrintControlModel(app: app), serviceFactory: { service }, slicer: MockPreparationSlicer(fixture: "single-plate.gcode.3mf"))
        model.localFile = URL(fileURLWithPath: Fixture.file("preparation-plates.3mf")); model.project = "test"
        await model.inspect()
        let slots = try XCTUnwrap(model.source?.slots)
        model.selectFilament(pla.id, slot: slots[0]); model.selectFilament(petg.id, slot: slots[1])
        model.plate = 3; model.variantName = "Tekerlek Siyah"
        model.modelLink = "https://example.com/models/126743"
        await model.prepare()
        XCTAssertEqual(model.failure, "Model bağlantısı bir MakerWorld model sayfası olmalı.")
        XCTAssertNil(model.prepared)
        model.modelLink = "https://makerworld.com/en/models/126743"
        await model.prepare()
        XCTAssertNil(model.failure)
        let version = try XCTUnwrap(model.prepared)
        XCTAssertEqual(version.source, "https://makerworld.com/en/models/126743")
        XCTAssertEqual(version.label, "tekerlek_siyah · V1")
        XCTAssertEqual(version.recipe?.isLocal, true, "bağlantı reçeteyi bağlantılı yapmaz")
    }
    func testMissingDownloadWaitsForBrowserAndMismatchedFileIsRejected() async throws {
        let test = TestApp(); defer { test.tearDown() }
        let service = PreparationService(finder: DownloadedModelFinder(directory: try downloads(withModel: false)), resolver: FilamentProfileResolver(directories: []))
        let model = PreparationViewModel(app: test.model, control: PrintControlModel(app: test.model), serviceFactory: { service })
        model.link = "https://makerworld.com/en/models/746690"; model.profileID = "679824"
        await model.inspect()
        XCTAssertNil(model.source)
        XCTAssertTrue(model.awaitsDownload)
        XCTAssertEqual(model.failure, PreparationFailure.notDownloaded.message)
        XCTAssertEqual(model.modelPage, URL(string: "https://makerworld.com/en/models/746690"))
        XCTAssertFalse(model.working)
        model.link = "https://makerworld.com/en/models/1234#profileId-679824"
        model.localFile = URL(fileURLWithPath: Fixture.file("preparation_746690.3mf"))
        await model.inspect()
        XCTAssertNil(model.source)
        XCTAssertFalse(model.awaitsDownload)
        XCTAssertEqual(model.failure, "Dosyadaki model numarası bağlantıyla eşleşmiyor.")
    }
    func testFinderTakesNewestMatchingProjectAndSkipsSlicedFiles() throws {
        let directory = try downloads(withModel: false)
        let old = directory.appendingPathComponent("old.3mf"), new = directory.appendingPathComponent("new.3mf")
        let sliced = directory.appendingPathComponent("newest.gcode.3mf")
        for file in [old, new, sliced] { try FileManager.default.copyItem(atPath: Fixture.file("preparation_746690.3mf"), toPath: file.path) }
        try FileManager.default.copyItem(atPath: Fixture.file("preparation.3mf"), toPath: directory.appendingPathComponent("other.3mf").path)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -3600)], ofItemAtPath: old.path)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -60)], ofItemAtPath: new.path)
        let finder = DownloadedModelFinder(directory: directory)
        let found = try XCTUnwrap(finder.find(modelID: "746690"))
        XCTAssertEqual(found.file.lastPathComponent, "new.3mf")
        XCTAssertEqual(found.others, ["old.3mf"], "seçilmeyen aday sonuçta görünür")
        XCTAssertNil(finder.find(modelID: "1234"))
    }
    func testLinkedModelRejectsFileWithoutModelNumber() async throws {
        let test = TestApp(); defer { test.tearDown() }
        let service = PreparationService(finder: DownloadedModelFinder(directory: try downloads(withModel: false)), resolver: FilamentProfileResolver(directories: []))
        let model = PreparationViewModel(app: test.model, control: PrintControlModel(app: test.model), serviceFactory: { service })
        model.link = "https://makerworld.com/en/models/746690#profileId-679824"
        model.localFile = URL(fileURLWithPath: Fixture.file("preparation.3mf"))
        await model.inspect()
        XCTAssertNil(model.source, "numarasız dosya bağlantıdaki modelin dosyası sayılmaz")
        XCTAssertEqual(model.failure, "Dosyada MakerWorld model numarası yok; bağlantıyla eşleştirilemez. Dosyayı yerel kaynak olarak kullanmak için bağlantıyı boş bırakın.")
    }
    private func sourceWithLayerCode(type: Int, gcode: String) throws -> URL {
        let directory = try downloads(withModel: false)
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("Metadata"), withIntermediateDirectories: true)
        try "<custom_gcodes_per_layer><plate><plate_info id=\"1\"/><layer top_z=\"5.08\" type=\"\(type)\" extruder=\"1\" gcode=\"\(gcode)\"/></plate></custom_gcodes_per_layer>"
            .write(to: directory.appendingPathComponent("Metadata/custom_gcode_per_layer.xml"), atomically: true, encoding: .utf8)
        let file = directory.appendingPathComponent("layer.3mf")
        try FileManager.default.copyItem(atPath: Fixture.file("preparation.3mf"), toPath: file.path)
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zip.arguments = ["-q", file.path, "Metadata/custom_gcode_per_layer.xml"]
        zip.currentDirectoryURL = directory
        try zip.run(); zip.waitUntilExit()
        XCTAssertEqual(zip.terminationStatus, 0)
        return file
    }
    private func inspect(_ file: URL, test: TestApp) async throws -> PreparationViewModel {
        let service = PreparationService(finder: DownloadedModelFinder(directory: try downloads(withModel: false)), resolver: FilamentProfileResolver(directories: []))
        let model = PreparationViewModel(app: test.model, control: PrintControlModel(app: test.model), serviceFactory: { service })
        model.localFile = file
        await model.inspect()
        return model
    }
    func testSourceWithFreeLayerGcodeIsRejected() async throws {
        let test = TestApp(); defer { test.tearDown() }
        let model = try await inspect(try sourceWithLayerCode(type: 4, gcode: "M104 S300"), test: test)
        XCTAssertNil(model.source, "serbest katman kodu dilimlenen baskıya ulaşmaz")
        XCTAssertEqual(model.failure, "Dosyada katmana eklenmiş serbest G-code var; Atölyem bu dosyayı hazırlamaz. Kodu Bambu Studio'da kaldırın ya da dosyayı orada dilimleyip içe aktarın.")
    }
    func testPrinterPauseInSourceIsKeptAsAWarning() async throws {
        let test = TestApp(); defer { test.tearDown() }
        try await test.startArchive()
        let model = try await inspect(try sourceWithLayerCode(type: 1, gcode: "M400 U1"), test: test)
        XCTAssertNil(model.failure)
        XCTAssertEqual(model.source?.layerStops, [5.08], "kullanıcıya dilimlenen dosyada bulunmayabileceği söylenir")
        if let directory = model.source?.directory { try? FileManager.default.removeItem(at: directory) }
    }
    func testInventoryReadFailureDoesNotLeaveAnUnretryableInspectedSource() async throws {
        let test = TestApp(); defer { test.tearDown() }
        let service = PreparationService(finder: DownloadedModelFinder(directory: try downloads()), resolver: FilamentProfileResolver(directories: []))
        let model = PreparationViewModel(app: test.model, control: PrintControlModel(app: test.model), serviceFactory: { service })
        model.link = "https://makerworld.com/en/models/746690#profileId-679824"
        await model.inspect()
        XCTAssertNil(model.source)
        XCTAssertNotNil(model.failure)
        XCTAssertFalse(model.working)
        await model.inspect()
        XCTAssertNil(model.source)
    }

    func testArchiveSwitchDuringSlicingDoesNotImportIntoNewArchive() async throws {
        let test = TestApp(); defer { test.tearDown() }
        try await test.startArchive()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let newArchive = root.appendingPathComponent("new_archive")
        try FileManager.default.createDirectory(at: newArchive.appendingPathComponent("projects"), withIntermediateDirectories: true)
        try PreparationProfiles.write(root, [("Porima PLA", "PLA"), ("Porima PETG", "PETG")])
        let app = test.model
        let pla = try test.addFilament(brand: "Porima", material: "PLA", color: "Siyah", hex: "")
        let petg = try test.addFilament(brand: "Porima", material: "PETG", color: "Mavi", hex: "")
        let service = PreparationService(finder: DownloadedModelFinder(directory: try downloads()), resolver: FilamentProfileResolver(directories: [root]))
        let slicer = MockPreparationSlicer(onSlice: { await app.useArchive(at: newArchive) })
        let model = PreparationViewModel(app: app, control: PrintControlModel(app: app), serviceFactory: { service }, slicer: slicer)
        model.link = "https://makerworld.com/en/models/746690#profileId-679824"; model.project = "test"
        await model.inspect()
        let slots = try XCTUnwrap(model.source?.slots)
        model.selectFilament(pla.id, slot: slots[0]); model.selectFilament(petg.id, slot: slots[1])
        await model.prepare()
        XCTAssertNil(model.prepared)
        XCTAssertTrue(model.failure?.contains("Arşiv değişti") == true)
        XCTAssertTrue(app.versions.isEmpty)
        model.reset()
    }

}
