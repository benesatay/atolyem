import XCTest
import AtolyemKit
@testable import Atolyem

@MainActor final class RecordDataTests: XCTestCase {
    private func records(started: Bool = true) -> (FakeRecordStore, RecordData, Feedback) {
        let feedback = Feedback(), store = FakeRecordStore()
        let data = RecordData(store: store, feedback: feedback)
        if started { data.start() }
        return (store, data, feedback)
    }

    private func job(_ id: String) -> PrintJob { PrintJob(id: id, state: "RUNNING", started: id, link_evidence: "unmatched") }

    private func settle(_ store: FakeRecordStore, batches: Int) async throws {
        for _ in 0..<50 where store.batches.count < batches { try await Task.sleep(nanoseconds: 10_000_000) }
    }

    func testWritesNeedLoadedLists() async throws {
        let (store, data, _) = records(started: false)
        XCTAssertFalse(data.isLoaded)
        XCTAssertThrowsError(try data.record(jobs: [job("a")])) { XCTAssertEqual(($0 as? AppFailure)?.message, RecordData.loadingMessage) }
        data.start()
        XCTAssertTrue(data.isLoaded)
        try data.record(jobs: [job("a")])
        try await settle(store, batches: 1)
        XCTAssertEqual(store.batches.count, 1)
    }

    func testNewStoreReplacesListsAndReceivesWrites() async throws {
        let (old, data, _) = records()
        old.put([job("a")])
        let next = FakeRecordStore()
        next.put([job("b")])

        data.use(next)
        XCTAssertTrue(data.isLoaded)
        XCTAssertEqual(data.jobs.map(\.id), ["b"])
        old.put([job("c")])
        XCTAssertEqual(data.jobs.map(\.id), ["b"], "eski deponun dinleyicisi kapanır")
        try data.record(jobs: [job("d")])
        try await settle(next, batches: 1)
        XCTAssertEqual(next.batches.count, 1)
        XCTAssertTrue(old.batches.isEmpty)
    }

    func testListsLoadOnceStoreIsGiven() {
        let data = RecordData(store: nil, feedback: Feedback())
        data.start()
        XCTAssertFalse(data.isLoaded)
        XCTAssertThrowsError(try data.ready())
        let store = FakeRecordStore()
        store.put([job("a")])
        data.use(store)
        XCTAssertTrue(data.isLoaded)
        XCTAssertEqual(data.jobs.map(\.id), ["a"])
    }

    /// Yazım onaylanmadan gelen eski liste, yazıcı gözlemini geri almaz.
    func testStaleListenerEventDoesNotRevertAPendingWrite() async throws {
        let (store, data, _) = records()
        try data.record(jobs: [job("a")])
        store.put([StoredFilament(id: "f", brand: "Porima", material: "PLA", color: "", hex: "", profile: "")])
        XCTAssertEqual(data.jobs.map(\.id), ["a"])
        try await settle(store, batches: 1)
        XCTAssertEqual(data.jobs.map(\.id), ["a"])
        XCTAssertEqual(data.spools.map(\.id), ["f"])
    }

    func testRejectedWriteIsShownAndListReturnsToTheRecords() async throws {
        let (store, data, feedback) = records()
        store.error = AppFailure(message: "İzin yok")
        try data.record(jobs: [job("a")])
        XCTAssertEqual(data.jobs.map(\.id), ["a"])
        for _ in 0..<50 where feedback.error == nil { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertEqual(feedback.error, "Baskı kaydı yazılamadı: İzin yok")
        XCTAssertTrue(data.jobs.isEmpty)
    }

    /// Kit FI-02: baskı geçmişi olan makara silinmez.
    func testUsedSpoolCannotBeDeleted() async throws {
        let (store, data, _) = records()
        let used = PrintJob(id: "a", state: "FINISH", started: "", link_evidence: "unmatched", filaments: [JobFilament(filament_id: "f", plate: 1, result: "empty")])
        store.put([used, StoredFilament(id: "f", brand: "Porima", material: "PLA", color: "", hex: "", profile: "", status: .empty)])
        do { try await data.delete("f"); XCTFail("Kullanılmış makara silinmemeli") } catch {}
        XCTAssertTrue(store.batches.isEmpty)
        XCTAssertEqual(data.spools.map(\.id), ["f"])
    }

    /// Kit PB-09: sürümü, işi ya da baskısı olan proje kayıtlardan silinmez; sürümsüz proje silinir.
    func testOnlyEmptyProjectIsDeleted() async throws {
        let (store, data, _) = records()
        store.put([Project(id: "p", name: "P", status: ""), Project(id: "q", name: "Q", status: ""),
                   ArchiveVersion(id: "v1", project: "p", variant: "a", number: 1, created: "2026-01-01")])
        do { try await data.deleteProject("p"); XCTFail("Sürümlü proje silinmemeli") } catch {}
        XCTAssertTrue(store.batches.isEmpty)
        try await data.deleteProject("q")
        XCTAssertEqual(data.projects.map(\.id), ["p"])
        XCTAssertEqual(store.batches.last?.map { "\($0.collection)/\($0.id)" }, ["projects/q"])
    }

    /// Proje ve sürüm listeleri de gelmeden yazım açılmaz; uygulamanın yazdığı sürüm yanıt beklemeden listeye girer.
    func testProjectsAndVersionsLoadAndWrite() async throws {
        let (store, data, _) = records()
        XCTAssertTrue(data.isLoaded)
        XCTAssertEqual(store.listens, RecordData.collections.count)
        let old = ArchiveVersion(id: "v1", project: "p", variant: "a", number: 1, created: "2026-01-01")
        store.put([Project(id: "p", name: "P", status: "prototype"), old])
        let new = ArchiveVersion(id: "v2", project: "p", variant: "a", number: 2, created: "2026-02-01")
        try await data.write(projects: [Project(id: "q/r", name: "Q", status: "prototype")], versions: [new])
        XCTAssertEqual(data.versions.map(\.id), ["v2", "v1"])
        XCTAssertEqual(data.projects.map(\.id), ["p", "q/r"])
        XCTAssertEqual(store.batches.last?.map { "\($0.collection)/\($0.id)" }, ["projects/q/r", "versions/v2"])
    }
}
