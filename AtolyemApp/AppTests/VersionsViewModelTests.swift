import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class VersionsViewModelTests: XCTestCase {
    func testRowsFollowArchiveVersionsWithProjectNames() {
        let test = TestApp(), app = test.model, coordinator = FakeCoordinator()
        let versions = VersionsViewModel(app: app, control: PrintControlModel(app: app), coordinator: coordinator)
        XCTAssertTrue(versions.rows.isEmpty)
        test.store.put([Fixture.version(id: "v1", final: 1), Project(id: "demo", name: "Demo", status: "")])
        XCTAssertEqual(versions.rows.map(\.id), ["v1"])
        XCTAssertEqual(versions.rows.first?.projectName, "Demo")
        versions.importFile()
        XCTAssertEqual(coordinator.routes, [.sheet(.importVersion)])
    }

    /// İşin sürümleri başlığın altında tabla sırasıyla; işi olmayan sürüm ayrı bölümde, satırı korunur (PB-07).
    func testVersionsAreGroupedUnderTheirBuild() throws {
        let test = TestApp(), app = test.model, coordinator = FakeCoordinator()
        let versions = VersionsViewModel(app: app, control: PrintControlModel(app: app), coordinator: coordinator)
        let plates = [BuildPlate(number: 1, name: "01_govde", parts: ""), BuildPlate(number: 2, name: "", parts: "")]
        test.store.put([Project(id: "demo", name: "Demo", status: ""),
                        Fixture.version(id: "v1", final: 0, created: "1"), Fixture.version(id: "v2", final: 0, created: "2"),
                        Fixture.version(id: "v3", final: 0, project: "other", created: "3"),
                        PrintBuild(id: "b", project: "demo", created: "1", plates: plates)])
        let loose = try XCTUnwrap(versions.rows.first { $0.id == "v3" })
        test.put(jobs: [PrintJob(id: "a", version_id: "v2", state: "FINISH", started: "1", link_evidence: "printer_file", build_id: "b", build_plate: 1),
                        PrintJob(id: "c", version_id: "v1", state: "FINISH", started: "2", link_evidence: "printer_file", build_id: "b", build_plate: 2)])
        XCTAssertEqual(versions.sections.map(\.id), ["b", ""])
        XCTAssertEqual(versions.sections[0].header?.subtitle, "2/2 tabla tamamlandı · 2 deneme")
        XCTAssertEqual(versions.sections[0].rows.map(\.id), ["v2", "v1"])
        XCTAssertEqual(versions.sections[0].rows.map(\.buildID), ["b", "b"])
        XCTAssertTrue(versions.sections[0].rows[0].detail.hasPrefix("01_govde · "))
        XCTAssertTrue(versions.sections[1].rows.first === loose)
        XCTAssertFalse(versions.hasLooseVersionsOnly)
        versions.sections[0].rows[1].openBuild()
        XCTAssertEqual(coordinator.routes, [.sheet(.build("b"))])
    }

    /// Kit PB-09: yalnız sürümü olmayan proje listelenir; vazgeçince yerinde kalır, onaylanınca klasörüyle ve kaydıyla silinir.
    func testEmptyProjectIsDeletedAfterConfirmation() async throws {
        let test = TestApp(), app = test.model
        defer { test.tearDown() }
        try await test.startArchive()
        let versions = VersionsViewModel(app: app, control: PrintControlModel(app: app), coordinator: FakeCoordinator())
        test.store.put([Project(id: "bos", name: "Boş", status: "accepted")])
        _ = try await app.archive { try $0.createProject(id: "bos", title: "Boş") }
        try await test.importVersion(model: Fixture.file("model.3mf"), sliced: Fixture.file("plates.gcode.3mf"))
        XCTAssertEqual(versions.emptyProjects.map(\.id), ["bos"])
        XCTAssertFalse(versions.requestDeletion(of: Project(id: "test", name: "Test", status: "accepted")))

        XCTAssertTrue(versions.requestDeletion(of: try XCTUnwrap(versions.emptyProjects.first)))
        versions.cancelProjectDeletion()
        XCTAssertNil(versions.deletingProject)
        let folder = try XCTUnwrap(app.root) + "/projects/bos"
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder))

        await versions.confirmDeletion(try XCTUnwrap(versions.emptyProjects.first))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder))
        XCTAssertEqual(app.projects.map(\.id), ["test"])
        XCTAssertTrue(versions.emptyProjects.isEmpty)
        XCTAssertNil(app.feedback.error)
        XCTAssertEqual(app.feedback.toast?.text, "Proje silindi")
    }

    /// Kit PB-10: ajanın temizliği listede görünür; Geri al kayıtları geri yazar, dosyaları arşivin çöpünden yerine koyar.
    func testAgentCleanupIsUndone() async throws {
        let test = TestApp(), app = test.model
        defer { test.tearDown() }
        try await test.startArchive()
        let versions = VersionsViewModel(app: app, control: PrintControlModel(app: app), coordinator: FakeCoordinator())
        test.store.put([Project(id: "bos", name: "Boş", status: "accepted")])
        _ = try await app.archive { try $0.createProject(id: "bos", title: "Boş") }
        let version = try await test.importVersion(model: Fixture.file("model.3mf"), sliced: Fixture.file("plates.gcode.3mf"))
        let stored = try await app.archive { try $0.files(version.id) }
        let path = try XCTUnwrap(stored).sliced

        let cleanup = try await app.cleanups.clean(versionIDs: [version.id], projectIDs: ["bos"])
        XCTAssertEqual(versions.cleanups.map(\.id), [cleanup.id])
        XCTAssertTrue(versions.cleanupDetail(cleanup).contains("Boş"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: path))

        await versions.undo(cleanup)
        XCTAssertEqual(app.feedback.toast?.text, CleanupText.undone)
        XCTAssertTrue(versions.cleanups.isEmpty)
        XCTAssertTrue(app.versions.contains { $0.id == version.id })
        XCTAssertTrue(app.projects.contains { $0.id == "bos" })
        XCTAssertTrue(FileManager.default.fileExists(atPath: path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: try XCTUnwrap(app.root) + "/projects/bos/manifest.yaml"))
        XCTAssertNil(test.store.documents[Cleanup.collection]?[cleanup.id])
    }

    /// Kit PB-10: başka yoldan geri alınan temizliğin dosyalarını kayıtlar dönünce yerine koyar.
    func testCleanupUndoneElsewhereIsRestoredOnTheMac() async throws {
        let test = TestApp(), app = test.model
        defer { test.tearDown() }
        try await test.startArchive()
        let version = try await test.importVersion(model: Fixture.file("model.3mf"), sliced: Fixture.file("plates.gcode.3mf"))
        let stored = try await app.archive { try $0.files(version.id) }
        let path = try XCTUnwrap(stored).sliced
        let cleanup = try await app.cleanups.clean(versionIDs: [version.id], projectIDs: [])

        _ = try await app.data.undo(cleanupID: cleanup.id)
        await app.cleanups.run()
        let restored = expectation(for: NSPredicate { _, _ in FileManager.default.fileExists(atPath: path) }, evaluatedWith: nil)
        await fulfillment(of: [restored], timeout: 5)
        let trash = try await app.archive { try $0.trashEntries() }
        XCTAssertTrue(trash.isEmpty)
    }
}
