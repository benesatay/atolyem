import XCTest
import ImageIO
import UniformTypeIdentifiers
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class AutomaticLightingTests: XCTestCase {
    private var test: TestApp!
    private var channel: FakeChannel!
    private var app: AppModel { test.model }
    private var lighting: AutomaticLighting { app.camera.lighting }

    override func setUp() async throws {
        test = TestApp()
        channel = FakeChannel()
        app.channel = channel
        _ = app.camera
    }

    override func tearDown() async throws {
        test.tearDown()
    }

    private func frames(gray: UInt8 = 19) throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 32,
                                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        context.setFillColor(gray: CGFloat(gray) / 255, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
        let image = try XCTUnwrap(context.makeImage())
        for _ in 0..<3 { lighting.update(app.monitor, cameraOpen: app.camera.isOpen, frame: image) }
    }

    private func report(_ state: String, _ light: PrinterReport.ChamberLight?, stale: Bool = false) {
        var monitor = Fixture.monitor(state, stale: stale)
        monitor.data.chamberLight = light
        app.monitor = monitor
    }

    private func expect(_ commands: [PrinterCommand]) async throws {
        for _ in 0..<100 where channel.commands.count < commands.count { try await Task.sleep(for: .milliseconds(5)) }
        try await Task.sleep(for: .milliseconds(15))
        XCTAssertEqual(channel.commands, commands)
    }

    func testDarkPreparationAndConfirmedFinish() async throws {
        XCTAssertTrue(lighting.enabled)
        report("IDLE", .off)
        XCTAssertFalse(app.camera.isOpen)
        report("PREPARE", .off)
        XCTAssertTrue(app.camera.isOpen)
        try await expect([])
        try frames(gray: 64)
        try await expect([])
        try frames(gray: 63)
        try await expect([.chamberLight(on: true)])
        report("RUNNING", .on)
        report("FINISH", .on)
        report("IDLE", .on)
        try await expect([.chamberLight(on: true), .chamberLight(on: false)])
        XCTAssertFalse(app.camera.isOpen)
    }

    func testDarkFramesRequireFreshKnownState() async throws {
        report("RUNNING", .off)
        try frames(gray: 210)
        try await expect([])
        report("RUNNING", .off, stale: true)
        try frames()
        report("RUNNING", nil)
        try frames()
        report("RUNNING", .unknown)
        try frames()
        try await expect([])
        report("PAUSE", .off)
        try frames()
        try await expect([.chamberLight(on: true)])
        report("FAILED", .off)
        try frames()
        try await expect([.chamberLight(on: true)])
    }

    func testCameraNeedsThreeConsecutiveDarkFrames() async throws {
        let streams = CameraStreams()
        channel.onCamera = { streams.open() }
        report("PREPARE", .off)
        for _ in 0..<100 where streams.count == 0 { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(streams.count, 1)
        let context = try XCTUnwrap(CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        func frame(_ gray: CGFloat) throws {
            context.setFillColor(gray: gray, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
            let data = NSMutableData()
            let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), nil)
            XCTAssertTrue(CGImageDestinationFinalize(destination))
            streams.yield(data as Data)
        }
        for gray in [0.1, 0.1, 0.8, 0.1, 0.1] { try frame(gray) }
        try await expect([])
        try frame(0.1)
        try await expect([.chamberLight(on: true)])
    }

    func testManualOffSurvivesReconnectUntilNextPrint() async throws {
        report("RUNNING", .off)
        try frames()
        try await expect([.chamberLight(on: true)])
        report("RUNNING", .on)
        await PrintControlModel(app: app).setLight(on: false)
        app.disconnect()
        app.channel = channel
        report("RUNNING", .off)
        try frames()
        report("FINISH", .off)
        try await expect([.chamberLight(on: true), .chamberLight(on: false)])
        report("PREPARE", .off)
        try frames()
        try await expect([.chamberLight(on: true), .chamberLight(on: false), .chamberLight(on: true)])
    }

    func testExistingLightAndExternalChangesAreProtected() async throws {
        report("PREPARE", .on)
        report("FINISH", .on)
        report("RUNNING", .on)
        report("RUNNING", .off)
        try frames()
        try await expect([])
        report("FINISH", .off)
        report("RUNNING", .off)
        try frames()
        try await expect([.chamberLight(on: true)])
        report("RUNNING", .on)
        report("RUNNING", .off)
        try frames()
        report("RUNNING", .on)
        report("FAILED", .on)
        try await expect([.chamberLight(on: true)])
    }

    func testRejectedRequestNeverOwnsTheLight() async throws {
        channel.sendError = PrinterError.commandRejected
        report("PREPARE", .off)
        try frames()
        try await expect([])
        channel.sendError = nil
        report("RUNNING", .off)
        try frames()
        try await expect([])
        report("RUNNING", .on)
        report("FINISH", .on)
        try await expect([])
        report("PREPARE", .off)
        try frames()
        try await expect([.chamberLight(on: true)])
    }

    func testDisabledChoicePersistsAndManualLightWorks() async throws {
        lighting.setEnabled(false)
        XCTAssertFalse(AutomaticLighting(app: app).enabled)
        report("RUNNING", .off)
        try frames()
        try await expect([])
        await PrintControlModel(app: app).setLight(on: true)
        lighting.setEnabled(true)
        report("RUNNING", .on)
        report("FINISH", .on)
        try await expect([.chamberLight(on: true)])
    }
}
