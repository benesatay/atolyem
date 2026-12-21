import XCTest
@testable import Atolyem
import AtolyemKit

/// Sözleşme sahte depoda ve kayıt dosyasında aynı koşar.
@MainActor final class LocalRecordStoreTests: XCTestCase {
    private var folder: URL!

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("atolyem-records-" + UUID().uuidString)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    private var file: URL { folder.appendingPathComponent(".atolyem/records.json") }

    private func emptyLocal() throws -> LocalRecordStore {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try RecordBackup([:]).encoded().write(to: file)
        return LocalRecordStore(url: file)
    }

    private func stores() throws -> [(String, any RecordStore)] {
        [("sahte", FakeRecordStore()), ("yerel", try emptyLocal())]
    }

    /// Dinleyicinin ilk teslimi; iki depo da açılışta güncel listeyi hemen verir.
    private func read<Record: StoredRecord>(_ type: Record.Type, from store: any RecordStore) throws -> [Record] {
        var result: Result<[Record], Error>?
        let listener = store.listen(type) { result = $0 }
        listener.cancel()
        return try XCTUnwrap(result).get()
    }

    private func spool(_ id: String) -> StoredFilament {
        StoredFilament(id: id, brand: "Porima", material: "PLA", color: "Kırmızı", hex: "#FF0000", profile: "")
    }

    // MARK: Sözleşme

    func testWrittenRecordsAreReadBackSorted() async throws {
        for (name, store) in try stores() {
            try await store.apply([.set(spool("b")), .set(spool("a"))])
            let records = try read(StoredFilament.self, from: store)
            XCTAssertEqual(records, [spool("a"), spool("b")], name)
        }
    }

    func testDeleteRemovesTheRecord() async throws {
        for (name, store) in try stores() {
            try await store.apply([.set(spool("a")), .set(spool("b"))])
            try await store.apply([.delete(StoredFilament.self, id: "a")])
            let records = try read(StoredFilament.self, from: store)
            XCTAssertEqual(records.map(\.id), ["b"], name)
        }
    }

    func testListenerGetsCurrentListThenEachWriteUntilRemoved() async throws {
        for (name, store) in try stores() {
            try await store.apply([.set(spool("a"))])
            var lists: [[String]] = []
            let listener = store.listen(StoredFilament.self) { lists.append((try? $0.get())?.map(\.id) ?? ["hata"]) }
            try await store.apply([.set(spool("b"))])
            listener.cancel()
            try await store.apply([.set(spool("c"))])
            XCTAssertEqual(lists, [["a"], ["a", "b"]], name)
        }
    }

    func testCollectionsStaySeparate() async throws {
        for (name, store) in try stores() {
            let version = Fixture.version(id: "v1", final: 1)
            try await store.apply([.set(spool("a")), .set(version)])
            let versions = try read(ArchiveVersion.self, from: store)
            let jobs = try read(PrintJob.self, from: store)
            XCTAssertEqual(versions, [version], name)
            XCTAssertEqual(jobs, [], name)
        }
    }

    // MARK: Dosya

    func testRecordsSurviveReopening() async throws {
        let store = try emptyLocal()
        try await store.apply([.set(spool("a")), .set(Fixture.version(id: "v1", final: 0))])
        let reopened = LocalRecordStore(url: file)
        let spools = try read(StoredFilament.self, from: reopened)
        let versions = try read(ArchiveVersion.self, from: reopened)
        XCTAssertEqual(spools, [spool("a")])
        XCTAssertEqual(versions.map(\.id), ["v1"])
    }

    /// Yedeği okuyan araçlar kayıt dosyasını da okur.
    func testFileIsTheBackupEncoding() async throws {
        let store = try emptyLocal()
        try await store.apply([.set(spool("a"))])
        let expected = try RecordBackup(projects: [], versions: [], jobs: [], builds: [], filaments: [spool("a")], filament_products: [], feedback: [],
                                       recommendations: [], cleanups: []).encoded()
        XCTAssertEqual(try Data(contentsOf: file), expected)
    }

    func testMissingFileFailsInsteadOfLookingEmpty() async throws {
        let store = LocalRecordStore(url: file)
        do { _ = try read(StoredFilament.self, from: store); XCTFail("Eksik dosya boş liste sayılmamalı") } catch {}
        do { try await store.apply([.set(spool("a"))]); XCTFail("Eksik dosyanın yerine yazılmamalı") } catch {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testCorruptFileIsNotOverwritten() async throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let corrupt = Data("{\"format\":".utf8)
        try corrupt.write(to: file)
        let store = LocalRecordStore(url: file)
        var failed = false
        let listener = store.listen(StoredFilament.self) { if case .failure = $0 { failed = true } }
        defer { listener.cancel() }
        XCTAssertTrue(failed)
        do { try await store.apply([.set(spool("a"))]); XCTFail("Bozuk dosyanın üstüne yazılmamalı") } catch {}
        XCTAssertEqual(try Data(contentsOf: file), corrupt)
    }

    func testOutsideChangeStopsTheWrite() async throws {
        let store = try emptyLocal()
        try await store.apply([.set(spool("a"))])
        let outside = try RecordBackup([:]).encoded()
        try outside.write(to: file)
        do { try await store.apply([.set(spool("b"))]); XCTFail("Dışarıda değişen dosya ezilmemeli") } catch {}
        XCTAssertEqual(try Data(contentsOf: file), outside)
        let records = try read(StoredFilament.self, from: store)
        XCTAssertEqual(records.map(\.id), ["a"])
    }

    func testDaysFirstWriteKeepsThePreviousFile() async throws {
        let store = try emptyLocal()
        let original = try Data(contentsOf: file)
        try await store.apply([.set(spool("a"))])
        try await store.apply([.set(spool("b"))])
        XCTAssertEqual(try Data(contentsOf: store.previousURL), original)
    }

    func testUnknownCollectionIsRefused() async throws {
        let store = try emptyLocal()
        do { try await store.apply([.set(Stray(id: "x"))]); XCTFail("Dosyanın tutmadığı koleksiyon reddedilmeli") } catch {}
        XCTAssertEqual(try Data(contentsOf: file), try RecordBackup([:]).encoded())
    }
}

private struct Stray: StoredRecord {
    static let collection = "stray"
    let id: String
}
