import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class ImportVersionViewModelTests: XCTestCase {
    func testNewProjectIDAvoidsExistingFolders() {
        let test = TestApp(), app = test.model
        test.store.put([Project(id: "raf", name: "Raf", status: "prototype"), Project(id: "raf_2", name: "Raf 2", status: "prototype")])
        let model = ImportVersionViewModel(app: app)
        XCTAssertEqual(model.project, "raf")
        XCTAssertEqual(model.projects.map(\.id), ["raf", "raf_2"])
        model.project = ImportVersionViewModel.newProjectTag
        model.newProjectName = "Raf"
        XCTAssertEqual(model.newProjectID, "raf_3")
    }

    func testStartsWithNewProjectWhenArchiveHasNone() {
        XCTAssertTrue(ImportVersionViewModel(app: TestApp().model).isNewProject)
    }

    func testSaveNeedsBothFilesConfirmationAndAProjectName() {
        let app = TestApp().model
        let model = ImportVersionViewModel(app: app)
        model.useModelFile("/tmp/a.3mf")
        model.useSlicedFile("/tmp/a.gcode.3mf")
        model.confirmed = true
        XCTAssertFalse(model.canSave)
        model.newProjectName = "Test"
        XCTAssertTrue(model.canSave)
        XCTAssertEqual(model.slicedFileName, "a.gcode.3mf")
        app.busy = true
        XCTAssertFalse(model.canSave)
        app.busy = false
        model.confirmed = false
        XCTAssertFalse(model.canSave)
    }

    func testSavedVersionIsConfirmed() async throws {
        let test = TestApp()
        defer { test.tearDown() }
        try await test.startArchive()
        _ = try test.addFilament(brand: "Porima", material: "PLA", color: "", hex: "")
        let model = ImportVersionViewModel(app: test.model)
        XCTAssertEqual(model.project, "test")
        model.useModelFile(Fixture.file("model.3mf"))
        model.useSlicedFile(Fixture.file("plates.gcode.3mf"))
        model.confirmed = true
        let saved = await model.save()
        XCTAssertTrue(saved, test.model.feedback.error ?? "")
        XCTAssertEqual(test.model.feedback.toast?.text, "Sürüm arşivlendi")
    }

    /// docs/memory-bank/filament-settings.md (FS-04): Smart PLA makarası varken Generic PLA ya da PETG ile dilimlenmiş dosya eklenmez.
    func testSlicedFileThatFitsNoSpoolIsNotImported() async throws {
        let test = TestApp()
        defer { test.tearDown() }
        try await test.startArchive()
        let limits = FilamentLimits(nozzleMin: 210, nozzleMax: 240, bedMin: 0, bedMax: 60)
        _ = try test.addFilament(brand: "Porima", material: "Smart PLA", color: "", hex: "", profile: "GFL99", limits: limits)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        func sliced(_ profile: String, _ id: String, _ type: String, _ nozzle: String) throws -> String {
            let path = directory.appendingPathComponent(UUID().uuidString + ".gcode.3mf").path
            try FileManager.default.copyItem(atPath: Fixture.file("plates.gcode.3mf"), toPath: path)
            try ProjectSettings.add(["filament_settings_id": [profile], "filament_ids": [id], "filament_type": [type], "nozzle_temperature": [nozzle]], to: path)
            return path
        }
        let model = ImportVersionViewModel(app: test.model)
        model.useModelFile(Fixture.file("model.3mf")); model.confirmed = true
        for (profile, id, type, nozzle) in [("Generic PLA @BBL A1", "GFL99", "PLA", "220"), ("Generic PETG @BBL A1", "GFG99", "PETG", "250"),
                                            ("Porima Smart PLA @BBL A1", "GFL99", "PLA", "250")] {
            model.useSlicedFile(try sliced(profile, id, type, nozzle))
            let saved = await model.save()
            XCTAssertFalse(saved, profile)
            XCTAssertFalse(model.filamentFindings.blocking.isEmpty, profile)
            XCTAssertFalse(model.canSave)
            XCTAssertNotNil(test.model.feedback.error)
        }
        XCTAssertTrue(test.model.versions.isEmpty)
        model.useSlicedFile(try sliced("Porima Smart PLA @BBL A1", "GFL99", "PLA", "230"))
        let saved = await model.save()
        XCTAssertTrue(saved)
    }
}
