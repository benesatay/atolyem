import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class LibraryViewModelTests: XCTestCase {
    func testSubtitleShowsScanDate() {
        let test = TestApp()
        test.put(models: (1...12).map { Fixture.model(id: "\($0)", scanned: "2026-10-17") })
        XCTAssertEqual(LibraryViewModel(app: test.model).subtitle, "12 model · koleksiyon taraması: 17 Ekim 2026")
    }

    func testSubtitleOmitsUnknownScanDate() {
        let test = TestApp()
        XCTAssertEqual(LibraryViewModel(app: test.model).subtitle, "0 model")
        test.put(models: [Fixture.model(id: "1")])
        XCTAssertEqual(LibraryViewModel(app: test.model).subtitle, "1 model")
    }

    /// Katalog ekran açıldıktan sonra da değişebilir; liste dinleyiciyle kurulur, arama aynı listeyi süzer.
    func testCatalogModelsBecomeSectionsAndFollowSearch() {
        let test = TestApp()
        let library = LibraryViewModel(app: test.model, coordinator: FakeCoordinator())
        XCTAssertTrue(library.sections.isEmpty)
        test.put(models: [Fixture.model(id: "1", collections: ["Kitchen"]), Fixture.model(id: "2", collections: ["bath"])])
        XCTAssertEqual(library.sections.map(\.name), ["bath", "Kitchen"])
        library.search = "bulunmayacak-bir-arama"
        library.load()
        XCTAssertTrue(library.sections.isEmpty)
        library.clearSearch()
        library.load()
        XCTAssertEqual(library.sections.count, 2)
        XCTAssertNil(test.model.feedback.error)
    }

    func testModelsAreGroupedByCollectionLargestFirst() {
        func model(_ id: String, _ collections: [String]) -> CatalogModel { CatalogModel(id: id, name: id, url: "", collections: collections) }
        let groups = LibraryViewModel.group([
            model("a", ["Kitchen"]), model("b", ["printer", "Kitchen"]), model("c", ["bath"]),
            model("d", ["printer"]), model("e", []), model("f", ["Kitchen", "Kitchen"]),
        ])
        XCTAssertEqual(groups.map(\.name), ["Kitchen", "printer", "bath", LibraryViewModel.uncollected])
        XCTAssertEqual(groups.map { $0.models.map(\.id) }, [["a", "b", "f"], ["b", "d"], ["c"], ["e"]])
    }

    /// Dışa aktarım yoksa koleksiyonlar sayfası açılır ve dosya beklenir; inen dosya kataloğu yeniler, yalnız yeni model ayrıntısı okunur.
    func testUpdateWaitsForTheBrowserExportAndRefreshesTheCatalog() async throws {
        let test = TestApp(), coordinator = FakeCoordinator()
        defer { test.tearDown() }
        let downloads = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: downloads) }
        test.put(models: [Fixture.model(id: "1", collections: ["bath"]), Fixture.model(id: "9", collections: ["printer"])])
        let asked = Asked()
        let source = MakerWorldCatalog(directory: downloads) { id in
            await asked.add(id)
            return CatalogDetail(profiles: ["PLA · 1 sa"], minutes: 60, description: "Yeni", tags: [])
        }
        let library = LibraryViewModel(app: test.model, coordinator: coordinator, source: source, poll: .milliseconds(10))

        await library.update()
        XCTAssertEqual(coordinator.opened, [ExternalLinks.makerWorldCollections(handle: "")])
        XCTAssertTrue(library.awaitsExport)
        let export = #"{"kind":"atolyem-makerworld-collections","handle":"maker","exported":"2026-10-28T12:00:00.000Z","collections":[{"name":"Kitchen","designs":[{"id":"1","title":"Kutu","creator":"a"},{"id":"2","title":"Kanca","creator":"b"},{"id":"../x","title":"Bozuk","creator":""}]}]}"#
        try Data(export.utf8).write(to: downloads.appendingPathComponent("atolyem-koleksiyonlar (1).json"))
        for _ in 0..<200 where library.awaitsExport || library.isUpdating { try await Task.sleep(nanoseconds: 10_000_000) }

        XCTAssertEqual(test.model.models.map(\.id), ["1", "2"])
        XCTAssertEqual(test.model.models.map(\.collections), [["Kitchen"], ["Kitchen"]])
        XCTAssertEqual(test.model.models.map(\.minutes), [90, 60], "bilinen model ayrıntısını korur")
        let fetched = await asked.ids
        XCTAssertEqual(fetched, ["2"])
        XCTAssertEqual(test.catalog.contents.handle, "maker")
        XCTAssertEqual(library.sections.map(\.name), ["Kitchen"])
        XCTAssertEqual(test.model.feedback.toast?.text, "Koleksiyonlar güncellendi: 2 model")

        await library.update()
        XCTAssertEqual(coordinator.opened.last, ExternalLinks.makerWorldCollections(handle: "maker"), "aynı dışa aktarım ikinci kez alınmaz")
        library.cancelUpdate()
        XCTAssertFalse(library.awaitsExport)
    }

    func testBookmarkletIsCopied() {
        let test = TestApp()
        LibraryViewModel(app: test.model).copyBookmarklet()
        XCTAssertEqual(test.workspace.copied, [MakerWorldCatalog.bookmarklet])
        XCTAssertTrue(MakerWorldCatalog.bookmarklet.hasPrefix("javascript:(async()=>"))
        XCTAssertFalse(MakerWorldCatalog.bookmarklet.contains("\n"), "yer imi adresi tek satırdır")
    }
}

private actor Asked {
    private(set) var ids: [String] = []
    func add(_ id: String) { ids.append(id) }
}
