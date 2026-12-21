import XCTest
import MetalKit
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class ToolpathPreviewViewModelTests: XCTestCase {
    func testLoadsThePlateAndStartsAtTheTopLayer() async {
        var requested: [Int] = []
        let source = ToolpathSamples.toolpath(layers: 3)
        let model = ToolpathPreviewViewModel(versionID: "v1") { plate, progress in
            await MainActor.run { requested.append(plate) }
            progress(0.5)
            return source
        }
        XCTAssertEqual(model.state, .idle)
        model.show(plate: 2)
        XCTAssertEqual(model.state, .loading(plate: 2, fraction: 0))
        await ToolpathSamples.settle(model)
        XCTAssertEqual(model.state, .loaded)
        XCTAssertEqual(model.plate, 2)
        XCTAssertEqual(model.layerCount, 3)
        XCTAssertEqual(model.topLayer, 2)
        XCTAssertEqual(model.layerLabel, "Katman 3 / 3 · 0,60 mm")
        XCTAssertEqual(model.legend.map(\.name), ["Dış duvar", "Destek", "Brim"], "türlerin sırası Studio'nunkidir")
        let scene = model.scene
        XCTAssertEqual(scene?.maximum.z, 0.6)
        XCTAssertEqual(scene?.minimum.x ?? 0, 0, accuracy: 0.01)
        XCTAssertEqual(scene?.maximum.x ?? 0, 10, accuracy: 0.01)

        model.show(plate: 2)
        XCTAssertEqual(model.state, .loaded, "aynı plaka yeniden okunmaz")
        XCTAssertEqual(requested, [2])
    }

    func testLayerSelectionTogglesAndClamps() async {
        let source = ToolpathSamples.toolpath(layers: 3)
        let model = ToolpathPreviewViewModel(versionID: "v1") { _, _ in source }
        model.show(plate: 1)
        await ToolpathSamples.settle(model)
        model.setTopLayer(0)
        XCTAssertEqual(model.layerLabel, "Katman 1 / 3 · 0,20 mm")
        model.setTopLayer(99)
        XCTAssertEqual(model.topLayer, 2)
        model.setTopLayer(-4)
        XCTAssertEqual(model.topLayer, 0)
        model.toggle(.support)
        XCTAssertEqual(model.hidden, [.support])
        XCTAssertEqual(model.legend.first { $0.feature == .support }?.isVisible, false)
        model.toggle(.support)
        XCTAssertTrue(model.hidden.isEmpty)
        model.setOnlyTopLayer(true)
        XCTAssertTrue(model.onlyTopLayer)
    }

    func testSwitchingPlateDropsTheEarlierLoadAndShowsFailures() async {
        let model = ToolpathPreviewViewModel(versionID: "v1") { plate, _ in
            if plate == 1 { try await Task.sleep(nanoseconds: 2_000_000_000); return Toolpath(points: [], layers: [], features: []) }
            throw ArchiveError("Plaka \(plate) dosyada yok.")
        }
        model.show(plate: 1)
        model.show(plate: 3)
        await ToolpathSamples.settle(model)
        XCTAssertEqual(model.state, .failed("Plaka 3 dosyada yok."))
        XCTAssertNil(model.scene)
        XCTAssertEqual(model.layerLabel, "")
    }

    func testCameraOrbitsZoomsAndPansWithinLimits() {
        var camera = ToolpathCamera(fitting: [0, 0, 0], [100, 100, 50])
        XCTAssertEqual(simd_distance(camera.target, [50, 50, 25]), 0, accuracy: 0.01, "simetrik kutuda hedef kutunun ortasıdır")
        let start = camera.distance
        camera.zoom(0.5)
        XCTAssertEqual(camera.distance, start / 2, accuracy: 0.001)
        camera.zoom(0.000001)
        XCTAssertEqual(camera.distance, 5)
        camera.orbit(dx: 0, dy: 10_000)
        XCTAssertLessThan(camera.pitch, .pi / 2)
        XCTAssertGreaterThan(camera.eye.z, camera.target.z)
        let before = camera.target
        camera.pan(dx: 10, dy: 0, height: 400)
        XCTAssertNotEqual(camera.target, before)
        XCTAssertEqual(camera.target.z, before.z, accuracy: 0.01, "yatay kaydırma yüksekliği değiştirmez")
        let projected = camera.viewProjection(aspect: 1.5) * SIMD4(camera.target, 1)
        XCTAssertEqual(projected.x / projected.w, 0, accuracy: 0.001, "hedef ekranın ortasındadır")
    }

    /// Uzun ince bir model (lamba) geniş karede küçük kalmamalı: köşeler kareden taşmaz, en az biri kenara dayanır.
    func testCameraFitsTheBoxToTheFrame() {
        let low = SIMD3<Float>(110, 120, 0), high = SIMD3<Float>(146, 140, 250)
        for aspect: Float in [1.5, 0.8, 3] {
            let camera = ToolpathCamera(fitting: low, high, aspect: aspect)
            let matrix = camera.viewProjection(aspect: aspect)
            var extent: Float = 0
            for i in 0..<8 {
                let corner = SIMD3(i & 1 == 0 ? low.x : high.x, i & 2 == 0 ? low.y : high.y, i & 4 == 0 ? low.z : high.z)
                let clip = matrix * SIMD4(corner, 1)
                let ndc = SIMD2(clip.x, clip.y) / clip.w
                XCTAssertLessThanOrEqual(max(abs(ndc.x), abs(ndc.y)), 1, "oran \(aspect): köşe karenin içinde")
                extent = max(extent, abs(ndc.x), abs(ndc.y))
            }
            XCTAssertGreaterThan(extent, 0.9, "oran \(aspect): model kareyi doldurur")
        }
    }

    func testPaletteNamesEveryFeatureOnceAndShaderCompiles() throws {
        let names = Toolpath.Feature.allCases.map(ToolpathPalette.name)
        XCTAssertEqual(Set(names).count, names.count)
        XCTAssertEqual(ToolpathPalette.table.count, 32)
        let renderer = try XCTUnwrap(ToolpathRenderer(), "gölgelendirici derlenmeli")
        renderer.attach(to: MTKView(frame: CGRect(x: 0, y: 0, width: 64, height: 64)))
        renderer.show(ToolpathScene(id: 1, plate: 1, toolpath: ToolpathSamples.toolpath(layers: 2)))
        renderer.topLayer = 1
        let image = try XCTUnwrap(renderer.image(width: 120, height: 80))
        XCTAssertEqual(renderer.camera.target.z, 0.2, accuracy: 0.05, "kamera ilk karede yolun ortasına oturur")
        XCTAssertEqual(image.width, 120)
        // Hedefin çevresinde destek yeşili bir piksel var: yol gerçekten çizildi (BGRA).
        let data = try XCTUnwrap(image.dataProvider?.data as Data?)
        let green = (35..<45).contains { row in (50..<70).contains { column in
            let pixel = (row * 120 + column) * 4
            return Int(data[pixel + 1]) > Int(data[pixel + 2]) + 60
        } }
        XCTAssertTrue(green)
    }
}
