import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class PlateGalleryViewModelTests: XCTestCase {
    private let preview = PlatePreview(number: 2, name: "", seconds: nil, grams: 12.4,
                                       filaments: [.init(slot: 1, type: "PLA", color: "#F9A846", grams: 12.4), .init(slot: 3, type: "", color: "", grams: nil)],
                                       image: nil)

    func testLoadsOnceAndPresentsEveryPlate() async {
        var reads = 0
        let gallery = PlateGalleryViewModel(versionID: "v1") { [preview] in reads += 1; return [preview] }
        XCTAssertEqual(gallery.state, .loading)
        await gallery.load()
        await gallery.load()
        XCTAssertEqual(reads, 1)
        let plate = try? XCTUnwrap(gallery.plates.first)
        XCTAssertEqual(plate?.title, "Plaka 2")
        XCTAssertEqual(plate?.detail, "Süre yok · 12,4 g")
        XCTAssertEqual(plate?.filaments, [.init(label: "Yuva 1 · PLA · 12,4 g", hex: "F9A846"), .init(label: "Yuva 3", hex: nil)])
        XCTAssertNil(plate?.image)
    }

    func testUnreadableFileShowsTheReason() async {
        let gallery = PlateGalleryViewModel(versionID: "v1") { throw ArchiveError("Dosya arşivdeki özetle eşleşmiyor.") }
        await gallery.load()
        XCTAssertEqual(gallery.state, .failed("Dosya arşivdeki özetle eşleşmiyor."))
        XCTAssertTrue(gallery.plates.isEmpty)
    }

    func testDecodesTheSlicedPlateImage() async throws {
        let path = Fixture.file("plate-previews.gcode.3mf")
        let gallery = PlateGalleryViewModel(versionID: "v1") { try ThreeMF.platePreviews(path) }
        await gallery.load()
        XCTAssertEqual(gallery.plates.map(\.number), [1, 2])
        XCTAssertEqual(gallery.plates.first?.image?.width, 4)
        XCTAssertEqual(gallery.plates.last?.detail.hasSuffix("12,4 g"), true)
    }
}
