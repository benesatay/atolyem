import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class FilamentsViewModelTests: XCTestCase {
    private var test: TestApp!
    private var coordinator: FakeCoordinator!
    private var filaments: FilamentsViewModel!
    private var store: FakeRecordStore { test.store }

    override func setUp() async throws {
        test = TestApp()
        coordinator = FakeCoordinator()
        filaments = FilamentsViewModel(app: test.model, coordinator: coordinator, catalog: FilamentCatalog(directory: FileManager.default.temporaryDirectory))
    }

    override func tearDown() async throws {
        test.tearDown()
    }

    func testAddEditAndDeleteKeepTheListInSync() async throws {
        try await test.startArchive()
        await filaments.load()
        XCTAssertTrue(filaments.rows.isEmpty)
        filaments.add()
        XCTAssertEqual(coordinator.routes, [.sheet(.filament(nil))])

        let limits = FilamentLimits(nozzleMin: 200, nozzleMax: 230, bedMin: 0, bedMax: 60)
        let added = await filaments.add(brand: "Porima", material: "PLA", color: "Gümüş", hex: "C0C0C0", profile: "", limits: limits)
        XCTAssertTrue(added)
        XCTAssertEqual(test.model.feedback.toast?.text, "Filament eklendi")
        let row = try XCTUnwrap(filaments.rows.first)
        XCTAssertEqual(row.title, row.filament.displayLabel)
        XCTAssertEqual(store.documents[StoredFilament.collection]?[row.id] as? StoredFilament, StoredFilament(row.filament), "Makara kayıtlara yazılır")
        XCTAssertEqual((store.documents[FilamentProduct.collection]?["porima pla"] as? FilamentProduct)?.limits, limits, "Aralık ürüne yazılır")
        let updated = await filaments.update(row.id, brand: "Porima", material: "PETG", color: "", hex: "", profile: "")
        XCTAssertTrue(updated)
        XCTAssertEqual(test.model.feedback.toast?.text, "Filament kaydedildi")
        XCTAssertEqual(filaments.products.map(\.title), ["Porima · PETG"])
        XCTAssertEqual((store.documents[StoredFilament.collection]?[row.id] as? StoredFilament)?.material, "PETG")

        filaments.rows[0].delete()
        XCTAssertEqual(filaments.deletingText, "Porima PETG")
        filaments.cancelDelete()
        XCTAssertNil(filaments.deletingFilament)
        filaments.rows[0].delete()
        let deleting = try XCTUnwrap(filaments.deletingFilament)
        filaments.cancelDelete()
        await filaments.confirmDelete(deleting)
        XCTAssertTrue(filaments.rows.isEmpty)
        XCTAssertEqual(test.model.feedback.toast?.text, "Filament silindi")
        XCTAssertEqual(store.documents[StoredFilament.collection]?.isEmpty, true)
    }

    /// docs/memory-bank/filament-products.md (FG-03): makaraların tek kaynağı kayıt dosyasıdır; dosya okunmadan düzenleme yoktur.
    func testEditingNeedsLoadedRecords() async throws {
        test.tearDown()
        test = TestApp(loaded: false)
        filaments = FilamentsViewModel(app: test.model, coordinator: coordinator, catalog: FilamentCatalog(directory: FileManager.default.temporaryDirectory))
        try await test.startArchive()
        let added = await filaments.add(brand: "Porima", material: "PLA", color: "", hex: "", profile: "")
        XCTAssertFalse(added)
        XCTAssertEqual(test.model.feedback.error, RecordData.loadingMessage)
        XCTAssertTrue(store.batches.isEmpty)
    }

    /// Kit FI-02: baskıda kullanılmış makaranın ürünü değişmez, silinmez; değişiklik kayıtlara yazılmaz.
    func testUsedSpoolKeepsItsProductAndCannotBeDeleted() async throws {
        let spool = Fixture.filament(id: "used1", material: "PLA", color: "Mavi")
        test.put(jobs: [PrintJob(id: "j1", state: "FINISH", started: "", link_evidence: "unmatched", filaments: [JobFilament(filament_id: spool.id, plate: 1, color: "Mavi", result: "available")])],
                 filaments: [spool])
        let updated = await filaments.update(spool.id, brand: "eSUN", material: "PLA", color: "Mavi", hex: "", profile: "")
        XCTAssertFalse(updated)
        XCTAssertEqual(test.model.feedback.error, "Kullanılmış veya gönderimi bekleyen makaranın ürün kimliği değiştirilemez; yeni makara ekleyin.")
        filaments.rows.first?.delete()
        await filaments.confirmDelete(spool)
        XCTAssertEqual(test.model.feedback.error, "Baskıda kullanılmış makara silinemez; durumunu güncelleyin.")
        XCTAssertTrue(store.batches.isEmpty)
        XCTAssertEqual(test.model.filaments.map(\.brand), ["Porima"])
    }

    func testRowEditOpensFormThroughCoordinator() async throws {
        try await test.startArchive()
        _ = await filaments.add(brand: "Porima", material: "PLA", color: "", hex: "", profile: "")
        let row = try XCTUnwrap(filaments.rows.first)
        row.edit()
        XCTAssertEqual(coordinator.routes, [.sheet(.filament(row.filament))])
    }

    func testProductColorSelectionAndNewSpoolTemplateKeepExistingIDs() async throws {
        try await test.startArchive()
        let first = Filament(id: "s1", brand: "Porima", material: "Silk PLA", color: "White", hex: "FFFFFF", profile: "", created: "", label: "Açık")
        test.put(filaments: [first, Filament(id: "s2", brand: "Porima", material: "Silk PLA", color: "White", hex: "FFFFFF", profile: "", created: "", status: .empty, label: "Yedek")])
        await filaments.load()
        XCTAssertEqual(filaments.products.count, 1)
        XCTAssertEqual(filaments.colors.count, 1)
        XCTAssertEqual(filaments.selectedRows.count, 2)
        filaments.addSelectedColor()
        guard case .sheet(.newSpool(let template)) = coordinator.routes.last else { return XCTFail("Renk şablonu açılmalı") }
        XCTAssertEqual(template.color, "White")
        let editor = FilamentFormViewModel(app: test.model, editor: filaments, template: template)
        editor.fields.draft.label = "Yeni"
        let saved = await editor.save()
        XCTAssertTrue(saved)
        XCTAssertEqual(filaments.rows.count, 3)
        XCTAssertTrue(filaments.rows.contains { $0.id == first.id })
        XCTAssertEqual(filaments.selectedRows.count, 3)
    }

    func testStudioImportNeedsPresets() {
        XCTAssertFalse(filaments.canImportFromStudio)
        XCTAssertEqual(filaments.importHelp, "Bambu Studio /Applications altında bulunamadı; profiller okunamıyor.")
    }

    func testStudioImportSaysHowManyWereAdded() async throws {
        let studio = FileManager.default.temporaryDirectory.appendingPathComponent("studio-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: studio) }
        let system = studio.appendingPathComponent("system"), user = studio.appendingPathComponent("user/1/filament")
        try FileManager.default.createDirectory(at: system, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        try Data(#"{"name":"Generic PLA @base","filament_id":"GFL99"}"#.utf8).write(to: system.appendingPathComponent("Generic PLA @base.json"))
        let noPresets = FilamentsViewModel(app: test.model, catalog: FilamentCatalog(directory: system, userDirectory: studio.appendingPathComponent("user")))
        XCTAssertEqual(noPresets.importHelp, "Bambu Studio'da kayıtlı kullanıcı filament profili yok.")

        try Data(#"{"name":"Porima PLA @BBL A1"}"#.utf8).write(to: user.appendingPathComponent("porima.json"))
        let catalog = FilamentCatalog(directory: system, userDirectory: studio.appendingPathComponent("user"))
        let filaments = FilamentsViewModel(app: test.model, catalog: catalog)
        XCTAssertTrue(filaments.canImportFromStudio)
        try await test.startArchive()
        await filaments.importFromStudio()
        XCTAssertEqual(filaments.products.map(\.title), ["Porima · PLA"])
        XCTAssertEqual(test.model.feedback.toast, Feedback.Toast(text: "Studio'dan 1 filament eklendi", isInfo: false))
        await filaments.importFromStudio()
        XCTAssertEqual(filaments.rows.count, 1)
        XCTAssertEqual(test.model.feedback.toast, Feedback.Toast(text: "Studio profillerinin hepsi zaten listede", isInfo: true))
    }

    func testListComesFromTheRecordsWithoutAnArchive() async {
        XCTAssertTrue(filaments.rows.isEmpty)
        test.put(filaments: [Fixture.filament(id: "f1")])
        XCTAssertEqual(filaments.rows.map(\.id), ["f1"])
        XCTAssertNil(test.model.feedback.error)
    }
}
