import XCTest
@testable import Atolyem
@testable import AtolyemKit

/// İş kuralı: docs/memory-bank/filament-feedback.md (FB-05).
@MainActor
final class FilamentCheckViewModelTests: XCTestCase {
    private let started = "2026-11-22T14:41:13+03:00", ended = "2026-11-22T19:05:00+03:00"

    private func pendingJob(id: String = "j1", filaments: [JobFilament] = [], versionID: String? = "v6", buildPlate: Int? = 3) -> PrintJob {
        PrintJob(id: id, version_id: versionID, project: "zurafa", variant: "tum_plakalar", number: 6, state: "FINISH", started: started, ended: ended,
                 link_evidence: "matched", filaments: filaments, filamentCheckPending: true, build_id: "b1", build_plate: buildPlate)
    }

    private func preview(_ number: Int, filaments: [PlatePreview.Filament] = []) -> PlatePreview {
        PlatePreview(number: number, name: "", seconds: 3600, grams: 40, filaments: filaments, image: nil)
    }

    private func model(_ test: TestApp, job: PrintJob, previews: [PlatePreview]) -> FilamentCheckViewModel {
        test.store.put([Project(id: "zurafa", name: "Zürafa lamba", status: ""),
                        PrintBuild(id: "b1", project: "zurafa", created: started, plates: [BuildPlate(number: 3, name: "Gövde", parts: "")])])
        test.put(jobs: [job], filaments: [Fixture.filament(id: "sari", color: "Sarı", hex: "FFCC00", profile: "GFL99")])
        return FilamentCheckViewModel(job: job, app: test.model) { _ in previews }
    }

    func testInfoNamesThePrintItsPlateAndTheSlicedFilament() async throws {
        let test = TestApp(); defer { test.tearDown() }
        let slot = PlatePreview.Filament(slot: 1, type: "PLA", color: "#FFCC00", grams: 12.5)
        let job = pendingJob(filaments: [JobFilament(filament_id: "sari", plate: 3)])
        let model = model(test, job: job, previews: [preview(1), preview(3, filaments: [slot])])
        XCTAssertNil(model.checkedPrint)
        await model.loadFilaments()
        let print = try XCTUnwrap(model.checkedPrint)
        XCTAssertEqual(print.title, "Zürafa lamba")
        XCTAssertEqual(print.version, "tum_plakalar · V6")
        XCTAssertEqual(print.plate, "Tabla 3 · Gövde")
        XCTAssertEqual(print.started, ArchiveDate.dateTime(started))
        XCTAssertNotEqual(print.started, started, "ISO metni okunup tarih-saate çevrilir")
        XCTAssertEqual(print.ended, ArchiveDate.dateTime(ended))
        XCTAssertEqual(print.outcome, "Bitti")
        let plate = try XCTUnwrap(model.slicedPlate)
        await plate.load()
        XCTAssertEqual(plate.plates.map(\.number), [3], "yalnız baskının dosyadaki plakası")
        XCTAssertEqual(plate.plates.first?.filaments, [.init(label: "Yuva 1 · PLA · 12,5 g", hex: "FFCC00")])
    }

    func testPlateOfAnUnsentPrintIsShownOnlyWhenTheFileHasOnePlate() async throws {
        let test = TestApp(); defer { test.tearDown() }
        let multi = model(test, job: pendingJob(), previews: [preview(1), preview(2)])
        await multi.loadFilaments()
        await multi.slicedPlate?.load()
        XCTAssertEqual(multi.slicedPlate?.state, .failed("Bu baskının dosyadaki plakası bilinmiyor."), "tabla numarası dosyanın plakası sayılmaz")
        let one = [preview(1)]
        let single = FilamentCheckViewModel(job: pendingJob(), app: test.model) { _ in one }
        await single.loadFilaments()
        await single.slicedPlate?.load()
        XCTAssertEqual(single.slicedPlate?.plates.map(\.number), [1])
        let unlinked = FilamentCheckViewModel(job: pendingJob(id: "unlinked", versionID: nil, buildPlate: nil), app: test.model) { _ in one }
        await unlinked.loadFilaments()
        XCTAssertNil(unlinked.slicedPlate)
        XCTAssertNil(unlinked.checkedPrint?.version)
        XCTAssertEqual(unlinked.checkedPrint?.plate, "Tablası bilinmiyor")
    }

    func testLaterWritesNothingAndTheCheckIsAskedAgain() async throws {
        let test = TestApp(); defer { test.tearDown() }
        let job = pendingJob()
        let model = model(test, job: job, previews: [])
        await model.loadFilaments()
        XCTAssertTrue(model.canDismissCheck)
        XCTAssertTrue(test.store.batches.isEmpty, "Sonra yanıt yazmaz")
        XCTAssertEqual(test.model.data.job(job.id)?.awaitsFilamentCheck, true)
        XCTAssertEqual(test.model.pendingFilamentJobs.map(\.id), [job.id], "yeniden açılışta yine sorulur")
    }

    func testDismissedPrintIsNotAskedAgainAndBindsNoSpool() async throws {
        let test = TestApp(); defer { test.tearDown() }
        let job = pendingJob()
        let model = model(test, job: job, previews: [])
        await model.loadFilaments()
        let dismissed = await model.dismissCheck()
        XCTAssertTrue(dismissed, test.model.feedback.error ?? "")
        let saved = try XCTUnwrap(test.model.data.job(job.id))
        XCTAssertFalse(saved.awaitsFilamentCheck)
        XCTAssertTrue(saved.filaments.isEmpty, "tahmini makara bağlanmaz")
        XCTAssertEqual(test.model.filaments.first?.status, .available)
        XCTAssertEqual(test.store.batches.count, 1)
        XCTAssertEqual(Set(test.store.batches[0].map(\.collection)), [PrintJob.collection])
        XCTAssertEqual((test.store.documents[PrintJob.collection]?[job.id] as? PrintJob)?.filamentCheckPending, false, "karar kayıtlardadır")
        XCTAssertEqual(test.model.pendingFilamentJobs, [])
        XCTAssertFalse(model.canDismissCheck)
        let again = await model.dismissCheck()
        XCTAssertFalse(again)
        XCTAssertEqual(test.store.batches.count, 1)
    }

    func testRejectedDismissIsShownAndTheCheckStaysPending() async throws {
        let test = TestApp(); defer { test.tearDown() }
        let job = pendingJob()
        let model = model(test, job: job, previews: [])
        await model.loadFilaments()
        test.store.error = AppFailure(message: "Offline")
        let dismissed = await model.dismissCheck()
        XCTAssertFalse(dismissed)
        XCTAssertNotNil(test.model.feedback.error)
        XCTAssertTrue(model.canDismissCheck)
        XCTAssertEqual(test.model.data.job(job.id)?.awaitsFilamentCheck, true)
    }
}
