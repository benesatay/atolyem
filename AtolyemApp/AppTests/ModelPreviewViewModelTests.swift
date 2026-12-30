import XCTest
import MetalKit
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class ModelPreviewViewModelTests: XCTestCase {
    /// 10 mm küp, tablanın ortasında; iki yüzü yeter, çizim ve en yüksek nokta için.
    private func cube(slot: Int, at x: Float = 95) -> ModelScene.Part {
        let vertices: [SIMD3<Float>] = [[x, 85, 0], [x + 10, 85, 0], [x + 10, 95, 0], [x, 95, 0], [x, 85, 10], [x + 10, 85, 10], [x + 10, 95, 10], [x, 95, 10]]
        return ModelScene.Part(name: "kup", slot: slot, vertices: vertices, indices: [4, 5, 6, 4, 6, 7, 0, 1, 5, 0, 5, 4])
    }

    private func scene() -> ModelScene {
        ModelScene(bed: [200, 180], colors: ["#FF0000", ""], plates: [
            ModelScene.Plate(number: 1, parts: [cube(slot: 1), cube(slot: 2)]),
            ModelScene.Plate(number: 3, parts: [cube(slot: 7)]),
        ])
    }

    func testLoadShowsTheFirstPlateWithFilamentColours() async {
        let model = ModelPreviewViewModel(versionID: "v1") { [scene = scene()] in scene }
        XCTAssertEqual(model.state, .idle)
        await model.load()
        XCTAssertEqual(model.state, .loaded)
        XCTAssertEqual(model.plateNumbers, [1, 3])
        XCTAssertEqual(model.plate, 1)
        let plate = model.scene
        XCTAssertEqual(plate?.bed, [200, 180])
        XCTAssertEqual(plate?.maximum, [200, 180, 10])
        XCTAssertEqual(plate?.minimum, [0, 0, 0])
        XCTAssertEqual(plate?.colors.first, [1, 0, 0, 1])
        XCTAssertEqual(plate?.colors.last, ModelPlateScene.fallbackColors[1], "rengi boş yuva yedek renkle çizilir")
        XCTAssertNil(model.message)
        XCTAssertEqual(model.accessibilityLabel, "Plaka 1 modeli, 2 parça")
    }

    func testPlateChosenBeforeLoadingIsKeptAndEmptyPlateSaysSo() async {
        let model = ModelPreviewViewModel(versionID: "v1") { [scene = scene()] in scene }
        model.show(plate: 3)
        await model.load()
        XCTAssertEqual(model.scene?.plate, 3)
        XCTAssertEqual(model.scene?.colors, [ModelPlateScene.fallbackColors[2]])
        model.show(plate: 2)
        XCTAssertEqual(model.scene?.plate, 2)
        XCTAssertEqual(model.scene?.bed, [200, 180], "boş plakada da tabla çizilir")
        XCTAssertEqual(model.message, "Bu plakada model yok.")
    }

    func testDimensionsFollowTheSelectedPlateAndExcludeSupportVolumes() async {
        let model = ModelPreviewViewModel(versionID: "v1") {
            let part = ModelScene.Part(name: "Model", slot: 1,
                                       vertices: [[83, 90, 12], [115, 90, 12], [83, 107.125, 18], [200, 180, 100]], indices: [0, 1, 2])
            let support = ModelScene.Part(name: "Destek", slot: 1, vertices: [[70, 70, 0], [125, 70, 0], [70, 80, 35]],
                                          indices: [0, 1, 2], isModelVolume: false)
            return ModelScene(bed: [200, 180], colors: [], plates: [
                ModelScene.Plate(number: 1, parts: [part, support]),
                ModelScene.Plate(number: 2, parts: [support]),
                ModelScene.Plate(number: 3, parts: [Self.solidCube()]),
            ])
        }
        XCTAssertNil(model.scene?.dimensionText)
        await model.load()
        XCTAssertEqual(model.scene?.dimensionText, "En 32 mm · Derinlik 17,125 mm · Yükseklik 6 mm")
        model.show(plate: 3)
        XCTAssertEqual(model.scene?.dimensionText, "En 30 mm · Derinlik 30 mm · Yükseklik 30 mm")
        model.show(plate: 2)
        XCTAssertNil(model.scene?.dimensionText)
        model.show(plate: 4)
        XCTAssertNil(model.scene?.dimensionText)
    }

    func testFailureIsShownAndRetried() async {
        let fails = Flag()
        let model = ModelPreviewViewModel(versionID: "v1") { [scene = scene()] in
            if fails.value { throw ArchiveError("Model okunamadı.") }
            return scene
        }
        await model.load()
        XCTAssertEqual(model.state, .failed("Model okunamadı."))
        fails.value = false
        await model.load()
        XCTAssertEqual(model.state, .loaded)
    }

    func testArchiveVersionWithoutMeshSaysThereIsNoModel() async throws {
        let test = TestApp()
        defer { test.tearDown() }
        try await test.startArchive()
        let version = try await test.importVersion(model: Fixture.file("model.3mf"), sliced: Fixture.file("plates.gcode.3mf"))
        let model = ModelPreviewViewModel(version: version, app: test.model)
        await model.load()
        XCTAssertEqual(model.state, .loaded)
        XCTAssertEqual(model.message, "Bu sürümün dosyasında model yok.")
    }

    func testColourParsingAcceptsOnlyKitHex() {
        XCTAssertEqual(ModelPlateScene.color(hex: "#00AE42"), [0, Float(0xAE) / 255, Float(0x42) / 255, 1])
        XCTAssertNil(ModelPlateScene.color(hex: ""))
        XCTAssertNil(ModelPlateScene.color(hex: "#00AE4"))
        XCTAssertNil(ModelPlateScene.color(hex: "#-0AE42"))
    }

    func testRendererDrawsThePartInItsColourOnTheBed() async throws {
        let model = ModelPreviewViewModel(versionID: "v1") {
            ModelScene(bed: [200, 180], colors: ["#FF0000"], plates: [ModelScene.Plate(number: 1, parts: [Self.solidCube()])])
        }
        await model.load()
        let renderer = try XCTUnwrap(ModelRenderer(), "gölgelendirici derlenmeli")
        renderer.attach(to: MTKView(frame: CGRect(x: 0, y: 0, width: 64, height: 64)))
        renderer.show(model.scene)
        let image = try XCTUnwrap(renderer.image(width: 120, height: 80))
        XCTAssertEqual(renderer.camera.target.x, 100, accuracy: 15, "kamera tablanın ortasına oturur")
        let data = try XCTUnwrap(image.dataProvider?.data as Data?)
        func pixel(_ row: Int, _ column: Int) -> (b: Int, g: Int, r: Int) {
            let index = (row * 120 + column) * 4
            return (Int(data[index]), Int(data[index + 1]), Int(data[index + 2]))
        }
        let red = (25..<55).contains { row in (45..<75).contains { column in let p = pixel(row, column); return p.r > p.g + 60 && p.r > p.b + 60 } }
        XCTAssertTrue(red, "küp kırmızı çizilir (BGRA)")
        let corner = pixel(0, 0)
        XCTAssertEqual(corner.r, Int(ToolpathRenderer.background.red * 255), accuracy: 2, "tabla dışında zemin rengi")
    }

    /// Altı yüzlü 30 mm küp, tablanın ortasında.
    nonisolated private static func solidCube() -> ModelScene.Part {
        let (a, b): (Float, Float) = (85, 115)
        let vertices: [SIMD3<Float>] = [[a, a - 10, 0], [b, a - 10, 0], [b, b - 10, 0], [a, b - 10, 0], [a, a - 10, 30], [b, a - 10, 30], [b, b - 10, 30], [a, b - 10, 30]]
        let faces: [UInt32] = [0, 2, 1, 0, 3, 2, 4, 5, 6, 4, 6, 7, 0, 1, 5, 0, 5, 4, 1, 2, 6, 1, 6, 5, 2, 3, 7, 2, 7, 6, 3, 0, 4, 3, 4, 7]
        return ModelScene.Part(name: "kup", slot: 1, vertices: vertices, indices: faces)
    }
}

private final class Flag: @unchecked Sendable {
    var value = true
}
