import XCTest
import AppKit
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class SendPlatesViewModelTests: XCTestCase {
    func testScrollOverPreviewMovesPrintOptionsAndOptionKeepsPageStill() async throws {
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 400, height: 240))
        let window = NSWindow(contentRect: scroll.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = scroll
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .legacy
        scroll.autohidesScrollers = false
        final class Renderer: CameraControlled {
            var camera = ToolpathCamera(fitting: .zero, SIMD3(repeating: 1))
        }
        let document = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 900))
        let preview = InteractiveMTKView<Renderer>(frame: document.bounds, device: nil)
        let renderer = Renderer()
        preview.renderer = renderer
        let initialDistance = renderer.camera.distance
        document.addSubview(preview)
        scroll.documentView = document
        preview.scrollsPage = true
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        scroll.layoutSubtreeIfNeeded()
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 320))
        let original = scroll.contentView.bounds.origin.y
        func wheel(_ flags: CGEventFlags) throws -> NSEvent {
            let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -80, wheel2: 0, wheel3: 0))
            event.flags = flags
            return try XCTUnwrap(NSEvent(cgEvent: event))
        }
        preview.scrollWheel(with: try wheel(.maskAlternate))
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertEqual(scroll.contentView.bounds.origin.y, original)
        let zoomed = renderer.camera.distance
        XCTAssertNotEqual(zoomed, initialDistance)
        preview.scrollWheel(with: try wheel([]))
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertNotEqual(scroll.contentView.bounds.origin.y, original)
        XCTAssertEqual(renderer.camera.distance, zoomed)
    }

    func testToolpathIsReadOnlyAfterItIsOpenedAndFollowsThePlate() {
        var read: [Int] = []
        let toolpath = ToolpathPreviewViewModel(versionID: "v1") { plate, _ in
            await MainActor.run { read.append(plate) }
            return Toolpath(points: [], layers: [], features: [])
        }
        let model = SendPlatesViewModel(versionID: "v1", plate: 1, gallery: PlateGalleryViewModel(versionID: "v1") { [] }, toolpath: toolpath)
        model.select(2)
        XCTAssertNil(toolpath.plate)
        XCTAssertFalse(model.showsToolpath)
        model.showToolpath()
        XCTAssertTrue(model.showsToolpath)
        XCTAssertEqual(toolpath.plate, 2)
        model.select(3)
        XCTAssertEqual(toolpath.plate, 3)
        model.hideToolpath()
        XCTAssertFalse(model.showsToolpath)
        model.select(1)
        XCTAssertEqual(toolpath.plate, 3)
        model.showToolpath()
        XCTAssertTrue(model.showsToolpath)
        XCTAssertEqual(toolpath.plate, 1)
    }
}
