import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class AppModelTests: XCTestCase {
    private var test: TestApp!

    override func setUp() async throws {
        test = TestApp()
    }

    override func tearDown() async throws {
        test.tearDown()
    }

    func testJobTitleUsesProjectNameWhenLinked() {
        let app = test.model
        test.store.put([Project(id: "kapi_kolu", name: "Kapı Kolu", status: "")])
        let linked = PrintJob(id: "1", version_id: "v", project: "kapi_kolu", variant: "standart", number: 1, state: "FINISH", started: "", link_evidence: "printer_file")
        XCTAssertEqual(app.title(for: linked), "Kapı Kolu")
        let unlinked = Fixture.job(state: "FINISH")
        XCTAssertEqual(app.title(for: unlinked), "Baskı")
        XCTAssertEqual(AppModel.title(for: unlinked, projects: [], files: [unlinked.id: "kapi.gcode.3mf"]), "kapi.gcode.3mf")
        XCTAssertEqual(app.projectName("silinmis"), "silinmis")
    }

    func testMonitorEventsFromClosedConnectionAreIgnored() async {
        let app = test.model
        var state = MonitorState.disconnected
        state.status = .connected
        state.stale = false
        await app.handle(.changed(state), session: UUID(), serial: "TESTSERIAL01")
        XCTAssertEqual(app.monitor.status, .disconnected)
        XCTAssertEqual(app.connection, "Bağlı değil")
    }

    func testArchiveRootIsReadFromInjectedDefaults() {
        test.defaults.set("/tmp/baska-arsiv", forKey: "archiveRoot")
        let feedback = Feedback()
        let data = RecordData(store: FakeRecordStore(), feedback: feedback)
        let app = AppModel(feedback: feedback, workspace: FakeWorkspace(), defaults: test.defaults, catalog: test.catalog, data: data)
        XCTAssertEqual(app.root, ProcessInfo.processInfo.environment["ATOLYEM_ARCHIVE"] ?? "/tmp/baska-arsiv")
    }

    func testChoosingEmptyFolderCreatesArchiveAndSwitchesRecords() async throws {
        let feedback = Feedback()
        let app = AppModel(feedback: feedback, workspace: FakeWorkspace(), defaults: test.defaults, catalog: test.catalog,
                           data: RecordData(store: nil, feedback: feedback, catalog: true))
        app.data.start()
        let first = try emptyFolder(), second = try emptyFolder()

        await app.useArchive(at: first)
        XCTAssertEqual(app.root, first.path)
        XCTAssertEqual(test.defaults.string(forKey: "archiveRoot"), first.path)
        XCTAssertTrue(app.booted)
        XCTAssertTrue(app.data.isLoaded)
        let spool = Filament(id: Filament.newID(), brand: "Marka", material: "PLA", color: "Yeşil", hex: "00FF00", profile: "", created: "",
                             status: .available, limits: FilamentLimits())
        try await app.data.save([spool])
        let saved = try JSONDecoder().decode(RecordBackup.self, from: Data(contentsOf: LocalRecordStore.url(archive: first.path)))
        XCTAssertEqual(saved.filaments.map(\.id), [spool.id])

        await app.useArchive(at: second)
        XCTAssertEqual(app.root, second.path)
        XCTAssertTrue(app.data.isLoaded)
        XCTAssertTrue(app.filaments.isEmpty, "yeni arşivin kayıtları okunur")
        XCTAssertNil(feedback.error)
    }

    func testFolderWithOtherContentIsNotTurnedIntoArchive() async throws {
        let app = test.model, before = app.root
        let folder = try emptyFolder()
        try Data().write(to: folder.appendingPathComponent("not.txt"))

        await app.useArchive(at: folder)
        XCTAssertEqual(app.root, before)
        XCTAssertNotNil(app.feedback.error)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("projects").path))
    }

    private func emptyFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("atolyem-root-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        TestLeftovers.add(folder: folder)
        return folder
    }

    func testFinishedPrintDoesNotCoverAnOpenSheet() async throws {
        try await test.startArchive()
        let app = test.model, coordinator = AppRouter()
        coordinator.show(.sheet(.importVersion))
        app.coordinator = coordinator
        var report = PrinterReport()
        report.gcode_state = "RUNNING"
        report.task_id = "1"
        await app.handle(.printState(report), session: app.printerSession, serial: "TESTSERIAL01")
        report.gcode_state = "FINISH"
        await app.handle(.printState(report), session: app.printerSession, serial: "TESTSERIAL01")
        XCTAssertEqual(app.jobs.count, 1)
        XCTAssertEqual(coordinator.sheet, .importVersion)
        coordinator.dismiss(); coordinator.presentNextSheet()
        XCTAssertEqual(coordinator.sheet, .review(try XCTUnwrap(app.jobs.first)))
        XCTAssertEqual(test.workspace.notifications.count, 1)
    }

    func testObservedPrintIsWrittenToTheRecords() async throws {
        try await test.startArchive()
        let app = test.model
        var report = PrinterReport()
        report.gcode_state = "RUNNING"
        report.task_id = "1"
        await app.handle(.printState(report), session: app.printerSession, serial: "TESTSERIAL01")
        report.gcode_state = "FINISH"
        await app.handle(.printState(report), session: app.printerSession, serial: "TESTSERIAL01")
        try await waitForWrites()
        let saved = try XCTUnwrap(test.store.documents["jobs"]?.values.first as? PrintJob)
        XCTAssertEqual(saved.state, "FINISH")
        XCTAssertEqual(saved.events.map(\.kind), ["FINISH"])
        XCTAssertEqual(app.jobs, [saved])
    }

    func testPrinterReportBeforeRecordsAreReadIsNotRecorded() async throws {
        test.tearDown()
        test = TestApp(loaded: false)
        try await test.startArchive()
        let app = test.model
        var report = PrinterReport()
        report.gcode_state = "RUNNING"
        await app.handle(.printState(report), session: app.printerSession, serial: "TESTSERIAL01")
        await app.handle(.printState(report), session: app.printerSession, serial: "TESTSERIAL01")
        XCTAssertTrue(app.jobs.isEmpty)
        XCTAssertTrue(test.store.batches.isEmpty)
    }

    /// FG-06: yedek dinleyicinin listelerinden günde bir kez yazılır; değişmeyen içerik dosyaya dokunmaz.
    func testRecordBackupIsWrittenOnceADayFromListenedRecords() async throws {
        try await test.startArchive()
        let app = test.model, path = try XCTUnwrap(app.root) + "/" + ArchiveStore.backupPath
        let first = try XCTUnwrap(FileManager.default.contents(atPath: path), "arşiv açılınca o günün yedeği yazılır")
        test.store.put([CatalogFeedback(id: "f", model_id: "m1", event_time: "t", event_type: "selected")])
        await app.backups.run()
        XCTAssertEqual(FileManager.default.contents(atPath: path), first, "aynı gün ikinci yedek alınmaz")
        await app.backups.run(now: Date().addingTimeInterval(86_400))
        let saved = try XCTUnwrap(FileManager.default.contents(atPath: path))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        XCTAssertEqual(Set(json.keys), ["format", "projects", "versions", "jobs", "builds", "filaments", "filament_products", "feedback", "recommendations", "cleanups"])
        XCTAssertEqual(Set(json.keys).subtracting(["format"]),
                       Set(RecordData.collections + RecordData.catalogCollections), "alan adı koleksiyon adıdır")
        XCTAssertEqual((json["feedback"] as? [[String: Any]])?.compactMap { $0["id"] as? String }, ["f"])
        XCTAssertEqual((json["projects"] as? [[String: Any]])?.compactMap { $0["id"] as? String }, ["test"])
        XCTAssertEqual(try JSONDecoder().decode(RecordBackup.self, from: saved).encoded(), saved, "yedek geri okunabilir ve aynı baytları verir")
    }

    /// Gözlem yazımı arkada sürer.
    private func waitForWrites() async throws {
        for _ in 0..<50 where test.store.batches.count < 2 { try await Task.sleep(nanoseconds: 10_000_000) }
    }

    func testBusyWorkRunsOnceAtATime() async {
        let app = test.model
        var runs = 0
        await app.whileBusy {
            XCTAssertTrue(app.busy)
            await app.whileBusy { runs += 10 }
            runs += 1
        }
        XCTAssertEqual(runs, 1)
        XCTAssertFalse(app.busy)
    }

    func testArchiveActionWhileBusySaysWhyNothingHappened() async {
        let app = test.model
        app.busy = true
        let result = await app.perform { _ in 1 }
        XCTAssertNil(result)
        XCTAssertEqual(app.feedback.toast, Feedback.Toast(text: Feedback.busyText, isInfo: true))
        var ran = false
        await app.whileBusy { ran = true }
        XCTAssertFalse(ran)
        XCTAssertTrue(app.busy)
    }
}
