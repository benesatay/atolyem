import XCTest
@testable import Atolyem
@testable import AtolyemKit

final class MakerWorldCatalogTests: XCTestCase {
    /// MakerWorld'ün model bilgisinden profil adı ve süresi, en kısa süre, düz metin açıklama ve etiketler okunur.
    func testDesignDetailBecomesProfilesAndPlainDescription() throws {
        let json = #"{"id":1,"summary":"<h2>Kutu</h2><p>İki&nbsp;parça &amp; vida</p>","tags":["storage"],"instances":[{"title":"PLA 0.2mm","prediction":6078},{"title":"PETG","prediction":4802},{"title":"","prediction":0}]}"#
        let detail = try XCTUnwrap(MakerWorldCatalog.detail(Data(json.utf8)))
        XCTAssertEqual(detail.profiles.count, 2)
        XCTAssertTrue(detail.profiles[0].hasPrefix("PLA 0.2mm · "), detail.profiles[0])
        XCTAssertEqual(detail.minutes ?? 0, 4802 / 60, accuracy: 0.001)
        XCTAssertEqual(detail.description, "Kutu\nİki parça & vida")
        XCTAssertEqual(detail.tags, ["storage"])
        XCTAssertNil(MakerWorldCatalog.detail(Data("<html>".utf8)))
    }

    /// Yalnız Atölyem'in dışa aktarımı alınır; en yeni dosya seçilir, sayısal olmayan kimlik düşer.
    func testLatestExportIsPickedAndForeignFilesAreIgnored() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func write(_ name: String, _ exported: String, kind: String = "atolyem-makerworld-collections") throws {
            let text = #"{"kind":"\#(kind)","handle":"h","exported":"\#(exported)","collections":[{"name":"c","designs":[{"id":"7","title":"t","creator":"m"},{"id":"x","title":"y","creator":""}]}]}"#
            try Data(text.utf8).write(to: folder.appendingPathComponent(name))
        }
        try write("atolyem-koleksiyonlar.json", "2026-10-27T10:00:00.000Z")
        try write("atolyem-koleksiyonlar (1).json", "2026-10-28T10:00:00.000Z")
        try write("atolyem-koleksiyonlar-2.json", "2026-10-29T10:00:00.000Z", kind: "baska")
        try write("baska.json", "2026-10-30T10:00:00.000Z")
        let source = MakerWorldCatalog(directory: folder) { _ in nil }
        let latest = try XCTUnwrap(source.latestExport(after: nil))
        XCTAssertEqual(latest.exported, ISO8601DateFormatter().date(from: "2026-10-28T10:00:00Z"))
        XCTAssertEqual(latest.collections, [CatalogCollection(name: "c", designs: [CatalogDesign(id: "7", name: "t", creator: "m")])])
        XCTAssertNil(source.latestExport(after: latest.exported))
    }
}
