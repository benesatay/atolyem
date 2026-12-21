import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class VersionRowViewModelTests: XCTestCase {
    private var test: TestApp!
    private var control: PrintControlModel!

    override func setUp() async throws {
        test = TestApp()
        control = PrintControlModel(app: test.model)
    }

    private func row(_ version: ArchiveVersion) -> VersionRowViewModel {
        VersionRowViewModel(version: version, projectName: "Demo", app: test.model, control: control)
    }

    func testPreviewWinsAndLoadsOnlyOnce() async throws {
        let image = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage())
        var reads = 0
        var covers = 0
        let row = VersionRowViewModel(version: Fixture.version(id: "v1", final: 0, source: "https://makerworld.com/en/models/123"),
            projectName: "Demo", app: test.model, control: control,
            readPreview: { reads += 1; return image }, loadCover: { _ in covers += 1; return nil })
        await row.loadPreview()
        await row.loadPreview()
        XCTAssertEqual(row.preview, image)
        XCTAssertEqual(reads, 1)
        XCTAssertEqual(covers, 0)
    }

    func testMissingPreviewUsesOnlyExplicitSourceID() async {
        var requested: [String] = []
        let url = URL(string: "https://makerworld.bblmw.com/cover.png")!
        let row = VersionRowViewModel(version: Fixture.version(id: "v1", final: 0, source: "https://makerworld.com/en/models/123-name"),
            projectName: "Demo", app: test.model, control: control,
            readPreview: { nil }, loadCover: { requested.append($0); return url })
        await row.loadPreview()
        XCTAssertEqual(requested, ["123"])
        XCTAssertEqual(row.cover, url)
    }

    func testPresentsVersionAndSendState() {
        let row = row(Fixture.version(id: "v1", final: 1, note: "Not", created: "2026-10-17T10:00:00Z"))
        XCTAssertTrue(row.isFinal)
        XCTAssertEqual(row.detail, "standart · V1 · 17 Eki 2026")
        XCTAssertEqual(row.note, "Not")
        XCTAssertNil(row.sourceURL)
        XCTAssertFalse(row.canPrint)
        XCTAssertEqual(row.printHelp, "Yazıcı bağlı değil.")
    }

    func testPlatesOpenThroughNavigation() {
        let version = Fixture.version(id: "v1", final: 0)
        let row = row(version)
        var routes: [AppRoute] = []
        row.onNavigate = { routes.append($0) }
        row.showPlates()
        XCTAssertEqual(routes, [.sheet(.plates(version))])
    }

    func testSourceOpensThroughClosure() {
        let source = "https://makerworld.com/en/models/1"
        let row = row(Fixture.version(id: "v1", final: 0, source: source))
        var opened: [URL] = []
        row.onOpenURL = { opened.append($0) }
        row.openSource()
        XCTAssertEqual(opened, [URL(string: source)!])
    }

    /// Kayıt kayıt dosyasından gelir; Finder arşivdeki dosyayı gösterir, dosyası bu arşivde olmayan sürüm açıklanır.
    func testRevealUsesTheArchivedFile() async throws {
        defer { test.tearDown() }
        try await test.startArchive()
        let version = try await test.importVersion(model: Fixture.file("model.3mf"), sliced: Fixture.file("plates.gcode.3mf"))
        await row(version).reveal()
        let files = try await test.model.archive { try $0.files(version.id) }
        let path = try XCTUnwrap(files).path
        XCTAssertEqual(test.workspace.revealed, [path])
        test.workspace.revealFinds = false
        await row(version).reveal()
        XCTAssertEqual(test.model.feedback.error, "Sürümün dosyası arşiv klasöründe bulunamadı: " + path)
        await row(Fixture.version(id: "v1", final: 0)).reveal()
        XCTAssertEqual(test.model.feedback.error, "Sürümün dosyaları bu arşivde yok; dosyayı sürüm olarak yeniden içe aktarın.")
    }

    func testPrintWithoutPrinterShowsBlocker() async {
        await row(Fixture.version(id: "v1", final: 0)).print()
        XCTAssertEqual(test.model.feedback.error, "Yazıcı bağlı değil.")
    }

    func testOpenInStudioNeedsVerifiedFile() async {
        await row(Fixture.version(id: "v1", final: 0)).openInStudio()
        XCTAssertTrue(test.workspace.studioFiles.isEmpty)
        XCTAssertNotNil(test.model.feedback.error)
    }

    func testStudioOpenFailureIsExplained() async throws {
        defer { test.tearDown() }
        try await test.startArchive()
        let model = Fixture.file("model.3mf"), sliced = Fixture.file("plates.gcode.3mf")
        let version = try await test.importVersion(model: model, sliced: sliced)
        test.workspace.studioError = CocoaError(.fileReadUnknown)
        await row(version).openInStudio()
        XCTAssertEqual(test.model.feedback.error, "Bambu Studio dosyayı açamadı; Studio'yu açıp yeniden dene.")
        test.workspace.studioError = AppFailure(message: "Bambu Studio /Applications altında bulunamadı.")
        await row(version).openInStudio()
        XCTAssertEqual(test.model.feedback.error, "Bambu Studio /Applications altında bulunamadı.")
    }

    /// Kit PB-12: saklanan sürüm kayda işaretlenir; kayıt yazılamazsa hata gösterilir.
    func testKeepMarkIsSavedAndItsFailureIsShown() async throws {
        let version = Fixture.version(id: "v1", final: 0)
        test.store.put([version])
        await row(version).setKept(true)
        XCTAssertEqual(test.model.versions.first?.keep, true)
        XCTAssertTrue(row(try XCTUnwrap(test.model.versions.first)).isKept)

        test.store.error = ArchiveError("disk dolu")
        await row(version).setKept(false)
        XCTAssertEqual(test.model.feedback.error?.hasPrefix("Sürümün saklama işareti kaydedilemedi: "), true)
    }
}
