import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class PlatesViewModelTests: XCTestCase {
    func testOpensTheFirstPlateModelAndLoadsLayersOnlyWhenAsked() async {
        let test = TestApp()
        defer { test.tearDown() }
        let version = Fixture.version(id: "v1", final: 0)
        let plates = [1, 2].map { PlatePreview(number: $0, name: "", seconds: nil, grams: nil, filaments: [], image: nil) }
        let gallery = PlateGalleryViewModel(versionID: version.id) { plates }
        var read: [Int] = []
        let preview = ToolpathPreviewViewModel(versionID: version.id) { plate, _ in
            await MainActor.run { read.append(plate) }
            return Toolpath(points: [], layers: [], features: [])
        }
        let scene = ModelPreviewViewModel(versionID: version.id) { ModelScene(bed: [256, 256], colors: [], plates: []) }
        let model = PlatesViewModel(version: version, app: test.model, gallery: gallery, model: scene, preview: preview)
        XCTAssertEqual(model.subtitle, "standart · V1")
        XCTAssertEqual(model.title, test.model.projectName("demo"))
        await model.start()
        XCTAssertEqual(model.selectedPlate, 1)
        XCTAssertEqual(model.mode, .model)
        XCTAssertTrue(model.hasLayers)
        XCTAssertEqual(scene.plate, 1)
        XCTAssertNil(preview.plate, "G-code katmanlar seçilmeden okunmaz")
        model.setMode(.layers)
        XCTAssertEqual(preview.plate, 1)
        model.select(2)
        XCTAssertEqual(model.selectedPlate, 2)
        XCTAssertEqual(scene.plate, 2)
        XCTAssertEqual(preview.plate, 2)
    }

    func testWithoutSlicedFilePlatesComeFromTheModel() async {
        let test = TestApp()
        defer { test.tearDown() }
        let version = Fixture.version(id: "v1", final: 0)
        let gallery = PlateGalleryViewModel(versionID: version.id) { throw ArchiveError("Arşiv dosyası bulunamıyor.") }
        let part = ModelScene.Part(name: "p", slot: 1, vertices: [[0, 0, 0], [1, 0, 0], [0, 1, 0]], indices: [0, 1, 2])
        let scene = ModelPreviewViewModel(versionID: version.id) {
            ModelScene(bed: [256, 256], colors: [], plates: [2, 4].map { ModelScene.Plate(number: $0, parts: [part]) })
        }
        let model = PlatesViewModel(version: version, app: test.model, gallery: gallery, model: scene)
        await model.start()
        XCTAssertFalse(model.hasLayers)
        XCTAssertEqual(model.modelPlates, [2, 4])
        XCTAssertEqual(model.selectedPlate, 2)
        model.select(4)
        XCTAssertEqual(scene.scene?.plate, 4)
    }
}
