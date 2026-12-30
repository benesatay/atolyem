import XCTest
@testable import Atolyem
import AtolyemKit

@MainActor final class VersionBrowserTests: XCTestCase {
    func testTimelineIncludesLooseVersionsAndKeepsBuildAndSelection() throws {
        let test = TestApp()
        defer { test.tearDown() }
        let app = test.model
        let list = VersionsViewModel(app: app, control: PrintControlModel(app: app))
        XCTAssertNil(list.selection(in: list.matches))
        let old = ArchiveVersion(id: "a", project: "case", variant: "handle_v5", number: 1, created: "2026-12-16T12:36:18Z")
        let recipe = PreparationRecipe(source: "", profileID: "", assignments: [
            MaterialAssignment(slot: 1, filamentID: "black", profileName: "Porima PETG")
        ])
        let new = ArchiveVersion(id: "b", project: "case", variant: "handle_v6_siyah", number: 1,
                                 created: "2026-12-16T15:42:16+03:00", recipe: recipe)
        let first = ArchiveVersion(id: "c", project: "other", variant: "parça", number: 2, created: "2026-12-16T15:29:00+03:00")
        test.store.put([old, first, new, Project(id: "case", name: "Bavul sapı tuşu", status: ""),
                        PrintBuild(id: "job", project: "case", created: old.created, plates: [BuildPlate(number: 1, name: "", parts: "")])])
        test.put(jobs: [PrintJob(id: "attempt", version_id: old.id, state: "FINISH", started: old.created,
                                 link_evidence: "printer_file", build_id: "job", build_plate: 1)])
        XCTAssertEqual(list.sections.first?.id, "job")
        XCTAssertEqual(list.matches.map(\.id), ["b", "a", "c"])
        let row = try XCTUnwrap(list.selection(in: list.matches))
        XCTAssertEqual(VersionBrowser.badge(row.version), "V6")
        XCTAssertEqual(VersionBrowser.subtitle(row.version), "siyah")
        XCTAssertEqual(row.version.label, "handle_v6_siyah · V1")
        XCTAssertEqual(list.projects(in: list.matches).map(\.count), [2, 1])
        list.select(try XCTUnwrap(list.matches.first { $0.id == old.id }))
        list.browser.oldestFirst = true
        XCTAssertEqual(list.matches.map(\.id), ["c", "a", "b"])
        XCTAssertEqual(list.selection(in: list.matches)?.id, old.id)
        list.browser.query = "bavul tusu v6 porima"
        XCTAssertEqual(list.matches.map(\.id), ["b"])
        let model = VersionInspectionViewModel(row: row, siblings: list.siblings(of: row))
        XCTAssertEqual(model.referenceID, old.id)
        list.browser.query = "yok"
        XCTAssertNil(list.selection(in: list.matches))
        model.update([new])
        XCTAssertNil(model.referenceID)
    }

    func testFileAndInspectionRemainAvailableWithoutPrinter() async throws {
        let test = TestApp()
        defer { test.tearDown() }
        try await test.startArchive()
        let app = test.model
        let control = PrintControlModel(app: app)
        let list = VersionsViewModel(app: app, control: control)
        let version = try await test.importVersion(model: Fixture.file("model.3mf"), sliced: Fixture.file("plate-previews.gcode.3mf"))
        let row = try XCTUnwrap(list.matches.first)
        let model = VersionInspectionViewModel(row: row, siblings: list.matches)
        await model.load()
        XCTAssertEqual(model.current?.version.id, version.id)
        XCTAssertTrue(model.canShowLayers)
        XCTAssertNil(model.displayedScene?.dimensionText)
        XCTAssertFalse(row.canPrint)
        row.requestDelete()
        XCTAssertEqual(list.deleting?.id, version.id)
        list.cancelDeletion()
        XCTAssertNil(list.deleting)
        let preparation = PreparationViewModel(app: app, control: control)
        preparation.title = "Taslak"
        await preparation.changeFilament(for: version)
        XCTAssertEqual(preparation.title, "Taslak")
        XCTAssertNil(preparation.source)
    }

    func testHistoryFollowsVersionAndSelectedPlateAndReloadsTheLocalLesson() async throws {
        let test = TestApp()
        defer { test.tearDown() }
        try await test.startArchive()
        let app = test.model
        let version = try await test.importVersion(model: Fixture.file("model.3mf"), sliced: Fixture.file("plate-previews.gcode.3mf"))
        let row = VersionRowViewModel(version: version, projectName: "Test", app: app, control: PrintControlModel(app: app))
        let model = VersionInspectionViewModel(row: row, siblings: [row])
        await model.load()
        XCTAssertTrue(model.historyKey.jobs.isEmpty)
        test.put(jobs: [
            PrintJob(id: "other", version_id: "other", state: "FINISH", started: "", link_evidence: "unmatched"),
            PrintJob(id: "unknown", version_id: version.id, project: "test", state: "FAILED", started: version.created,
                     link_evidence: "printer_file", build_plate: 1),
            PrintJob(id: "second", version_id: version.id, project: "test", state: "FINISH", started: version.created,
                     link_evidence: "sent_from_app", filaments: [JobFilament(filament_id: "spool", plate: 2)], build_plate: 1)
        ])
        await model.loadHistory()
        model.selectPlate(1)
        XCTAssertEqual(model.attempts.map(\.id), ["unknown"])
        XCTAssertTrue(model.attempts.first?.title.contains("Plaka bilinmiyor") == true)
        model.selectPlate(2)
        let pending = try XCTUnwrap(model.attempts.first { $0.id == "second" })
        XCTAssertNil(pending.lesson)
        XCTAssertEqual(pending.summary, "Ayrıntı henüz kaydedilmedi.")
        let folder = URL(fileURLWithPath: try XCTUnwrap(app.root)).appendingPathComponent("projects/test/diagnostics/print_results")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("second.json")
        try """
        {"job":"second","version":"\(version.id)","plate":2,"confirmed":[],"observations":["İz var"],"experiments":[],"unknown":[],
         "brand":"Porima","material":"PETG","color":"Mavi","calibration":{"printer":"A1","profile":"PETG","nozzleDiameter":0.4,"k":0.03}}
        """.write(to: url, atomically: true, encoding: .utf8)
        let initialKey = model.historyKey
        model.refreshHistory()
        XCTAssertNotEqual(model.historyKey, initialKey)
        await model.loadHistory()
        let result = try XCTUnwrap(model.attempts.first { $0.id == "second" })
        XCTAssertEqual(result.lesson?.observations, ["İz var"])
        XCTAssertEqual(result.filament, "Porima · PETG · Mavi")
        XCTAssertTrue(result.calibration?.contains("K 0.03") == true)
        XCTAssertNil(result.summary)
        try "invalid".write(to: url, atomically: true, encoding: .utf8)
        await model.loadHistory()
        let broken = try XCTUnwrap(model.attempts.first { $0.id == "second" })
        XCTAssertNil(broken.lesson)
        XCTAssertEqual(broken.summary, "Baskı ayrıntıları okunamadı.")
    }

    func testChangeUsesNewSpoolProfileWithoutLosingProcess() async throws {
        let test = TestApp()
        defer { test.tearDown() }
        try await test.startArchive()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.copyItem(atPath: Fixture.file("preparation_746690.3mf"),
                                         toPath: directory.appendingPathComponent("Cable_Organizer.3mf").path)
        let service = PreparationService(finder: DownloadedModelFinder(directory: directory),
                                         resolver: FilamentProfileResolver(directories: [directory]))
        let preparation = PreparationViewModel(app: test.model, control: PrintControlModel(app: test.model), serviceFactory: { service })
        defer { preparation.reset() }
        let overrides = StudioOverrides(process: ["wall_loops": "5"], filaments: [.init(slot: 1, values: ["nozzle_temperature": "240"])])
        let recipe = PreparationRecipe(source: "https://makerworld.com/en/models/746690", profileID: "679824",
                                       assignments: [], overrides: overrides)
        let version = ArchiveVersion(id: "a", project: "test", variant: "ince", number: 1, created: "", recipe: recipe)
        await preparation.changeFilament(for: version)
        XCTAssertNotNil(preparation.source)
        XCTAssertNil(preparation.prepared)
        XCTAssertTrue(preparation.selected.isEmpty)
        XCTAssertTrue(preparation.overrides.filaments.isEmpty)
        XCTAssertEqual(preparation.overrides.process, overrides.process)
    }
}
