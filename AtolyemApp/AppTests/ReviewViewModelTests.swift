import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class ReviewViewModelTests: XCTestCase {
    func testLikingUnlinkedPrintNeedsConfirmedVersion() {
        let review = ReviewViewModel(job: Fixture.job(state: "FINISH"), app: TestApp().model)
        XCTAssertTrue(review.needsVersionChoice)
        XCTAssertFalse(review.canLike)
        XCTAssertTrue(review.canDislike)
        review.version = "v1"
        XCTAssertFalse(review.canLike)
        XCTAssertFalse(review.canDislike)
        review.confirmed = true
        XCTAssertTrue(review.canLike)
    }

    func testLinkedPrintAsksForSourceOnlyWhenMissing() {
        let test = TestApp(), app = test.model
        test.store.put([Project(id: "demo", name: "Demo", status: ""), Fixture.version(id: "v1", final: 0)])
        let review = ReviewViewModel(job: Fixture.job(state: "FINISH", versionID: "v1"), app: app)
        XCTAssertFalse(review.needsVersionChoice)
        XCTAssertTrue(review.canLike)
        XCTAssertTrue(review.asksForSource)
        XCTAssertEqual(review.title, "Demo")
        XCTAssertEqual(review.detail, "standart · V1")
        XCTAssertFalse(ReviewViewModel(job: Fixture.job(state: "FAILED", versionID: "v1"), app: app).canLike)
        test.store.put([Fixture.version(id: "v1", final: 0, source: "https://makerworld.com/en/models/1")])
        XCTAssertFalse(review.asksForSource)
    }

    /// Bitmiş ve kontrol bekleyen iş kayıtlarda; `spool` verilirse işe bağlı ve teyit bekliyor.
    private func finishedJob(_ test: TestApp, spool: Filament? = nil, plate: Int = 1, reported: PrinterSpool? = nil, inventory: [Filament] = []) -> PrintJob {
        let job = PrintJob(id: "j1", state: "FINISH", started: "2026-10-26T10:00:00+03:00", link_evidence: "unmatched",
                           filaments: spool.map { [JobFilament(filament_id: $0.id, plate: plate)] } ?? [], filamentCheckPending: true, spool: reported)
        let pending = spool.map { Filament(id: $0.id, brand: $0.brand, material: $0.material, color: $0.color, hex: $0.hex, profile: $0.profile, created: "", status: .pending) }
        test.put(jobs: [job], filaments: (pending.map { [$0] } ?? []) + inventory)
        return job
    }

    func testMissingSpoolColorNeverBlocksReviewOrChangesInventory() async throws {
        let test = TestApp(); defer { test.tearDown() }
        try await test.startArchive()
        let job = finishedJob(test, spool: Fixture.filament(id: "s1", brand: "eSUN", material: "PETG"), plate: 2)
        let review = ReviewViewModel(job: job, app: test.model)
        XCTAssertTrue(review.canDislike)
        let saved = await review.save(liked: false)
        XCTAssertTrue(saved, test.model.feedback.error ?? "")
        XCTAssertEqual(test.model.filaments.first?.color, "")
        XCTAssertEqual(test.model.filaments.first?.status, .pending)
        XCTAssertEqual(test.model.data.job(job.id)?.verdict, "revise")
        XCTAssertEqual(test.model.data.job(job.id)?.awaitsFilamentCheck, true)
    }

    func testFilamentReadStillLoadsWhileAnotherOperationIsBusy() async throws {
        let test = TestApp(); defer { test.tearDown() }
        let job = finishedJob(test, spool: Fixture.filament(id: "s1", brand: "eSUN", material: "PETG"), plate: 2)
        test.model.busy = true
        let model = FilamentCheckViewModel(job: job, app: test.model)
        await model.loadFilaments()
        XCTAssertTrue(model.filamentsLoaded)
        XCTAssertEqual(model.filamentDrafts.count, 1)
        XCTAssertTrue(model.checkPending)
        XCTAssertTrue(test.model.busy)
    }

    func testCheckNeedsTheRecordsBeforeItIsDrawn() async {
        let test = TestApp(loaded: false); defer { test.tearDown() }
        let model = FilamentCheckViewModel(job: Fixture.job(state: "FINISH"), app: test.model)
        await model.loadFilaments()
        XCTAssertFalse(model.filamentsLoaded)
        XCTAssertEqual(model.filamentFailure, RecordData.loadingMessage)
    }

    func testBusyArchiveBlocksBothAnswers() {
        let app = TestApp().model
        let review = ReviewViewModel(job: Fixture.job(state: "FINISH", versionID: "v1"), app: app)
        app.busy = true
        XCTAssertFalse(review.canLike)
        XCTAssertFalse(review.canDislike)
    }

    func testSavedReviewIsConfirmed() async throws {
        let test = TestApp()
        defer { test.tearDown() }
        try await test.startArchive()
        let app = test.model
        var report = PrinterReport()
        report.gcode_state = "RUNNING"
        report.task_id = "1"
        await app.handle(.printState(report), session: app.printerSession, serial: "TESTSERIAL01")
        report.gcode_state = "FINISH"
        await app.handle(.printState(report), session: app.printerSession, serial: "TESTSERIAL01")
        let review = ReviewViewModel(job: try XCTUnwrap(app.jobs.first), app: app)
        let saved = await review.save(liked: false)
        XCTAssertTrue(saved, app.feedback.error ?? "")
        XCTAssertEqual(app.feedback.toast?.text, "Değerlendirme kaydedildi")
    }
    func testFilamentCheckCanBeSavedWithoutModelVerdict() async throws {
        let test = TestApp(); defer { test.tearDown() }
        let job = finishedJob(test, spool: Fixture.filament(id: "s1"))
        let review = FilamentCheckViewModel(job: job, app: test.model)
        await review.loadFilaments()
        review.filamentDrafts[0].empty = true
        let missingColor = await review.saveFilaments()
        XCTAssertFalse(missingColor)
        review.filamentDrafts[0].color = "Sarı"
        let saved = await review.saveFilaments()
        XCTAssertTrue(saved, test.model.feedback.error ?? "")
        XCTAssertEqual(test.model.filaments.first?.status, .empty)
        XCTAssertNil(test.model.data.job(job.id)?.verdict)
        XCTAssertEqual(test.store.batches.count, 1, "iş ve makara tek yazımda")
        XCTAssertEqual(Set(test.store.batches[0].map(\.collection)), [PrintJob.collection, StoredFilament.collection])
    }
    func testReportedSpoolIsPreselectedAndAnswerBindsItToTheJob() async throws {
        let test = TestApp(); defer { test.tearDown() }
        var reported = PrinterSpool(); reported.tray_type = "PETG"; reported.tray_info_idx = "GFG99"; reported.tray_color = "000000FF"
        let job = finishedJob(test, reported: reported, inventory: [Fixture.filament(id: "esun", brand: "eSUN", material: "PETG", color: "Siyah", hex: "000000", profile: "GFG99"),
                                                                 Fixture.filament(id: "porima", profile: "GFL99")])
        let catalog = FilamentCatalog(directory: URL(fileURLWithPath: "/var/empty"))
        let model = FilamentCheckViewModel(job: job, app: test.model, catalog: catalog)
        await model.loadFilaments()
        XCTAssertEqual(model.reportedName, "PETG")
        XCTAssertEqual(model.plan?.needsChoice, false)
        XCTAssertEqual(model.filamentDrafts.first?.color, "Siyah")
        model.filamentDrafts[0].empty = true
        let saved = await model.saveFilaments()
        XCTAssertTrue(saved, test.model.feedback.error ?? "")
        XCTAssertEqual(test.model.data.job(job.id)?.filamentIDs, ["esun"])
        XCTAssertEqual(test.model.data.job(job.id)?.awaitsFilamentCheck, false)
        XCTAssertEqual(test.model.pendingFilamentJobs, [])
    }

}
