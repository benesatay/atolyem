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
        hour(19)
    }

    override func tearDown() async throws {
        test.tearDown()
    }

    private func hour(_ value: Int) {
        lighting.now = { Calendar.current.date(bySettingHour: value, minute: 0, second: 0, of: Date())! }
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

    func testNightPreparationAndConfirmedFinish() async throws {
        XCTAssertTrue(lighting.enabled)
        report("IDLE", .off)
        XCTAssertFalse(app.camera.isOpen)
        report("PREPARE", .off)
        XCTAssertTrue(app.camera.isOpen)
        try await expect([.chamberLight(on: true)])
        report("RUNNING", .on)
        report("FINISH", .on)
        report("IDLE", .on)
        try await expect([.chamberLight(on: true), .chamberLight(on: false)])
        XCTAssertFalse(app.camera.isOpen)
    }

    func testEveningTransitionRequiresFreshKnownState() async throws {
        hour(7)
        report("RUNNING", .off)
        try await expect([])
        hour(19)
        report("RUNNING", .off, stale: true)
        report("RUNNING", nil)
        report("RUNNING", .unknown)
        try await expect([])
        report("PAUSE", .off)
        try await expect([.chamberLight(on: true)])
        report("FAILED", .off)
        try await expect([.chamberLight(on: true)])
    }

    func testDaylightNeedsThreeConsecutiveDarkFrames() async throws {
        hour(12)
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
        try await expect([.chamberLight(on: true)])
        report("RUNNING", .on)
        await PrintControlModel(app: app).setLight(on: false)
        app.disconnect()
        app.channel = channel
        report("RUNNING", .off)
        report("FINISH", .off)
        try await expect([.chamberLight(on: true), .chamberLight(on: false)])
        report("PREPARE", .off)
        try await expect([.chamberLight(on: true), .chamberLight(on: false), .chamberLight(on: true)])
    }

    func testExistingLightAndExternalChangesAreProtected() async throws {
        report("PREPARE", .on)
        report("FINISH", .on)
        report("RUNNING", .on)
        report("RUNNING", .off)
        try await expect([])
        report("FINISH", .off)
        report("RUNNING", .off)
        try await expect([.chamberLight(on: true)])
        report("RUNNING", .on)
        report("RUNNING", .off)
        report("RUNNING", .on)
        report("FAILED", .on)
        try await expect([.chamberLight(on: true)])
    }

    func testRejectedRequestNeverOwnsTheLight() async throws {
        hour(6)
        channel.sendError = PrinterError.commandRejected
        report("PREPARE", .off)
        try await expect([])
        channel.sendError = nil
        report("RUNNING", .off)
        try await expect([])
        report("RUNNING", .on)
        report("FINISH", .on)
        try await expect([])
        report("PREPARE", .off)
        try await expect([.chamberLight(on: true)])
    }

    func testDisabledChoicePersistsAndManualLightWorks() async throws {
        lighting.setEnabled(false)
        XCTAssertFalse(AutomaticLighting(app: app).enabled)
        report("RUNNING", .off)
        try await expect([])
        await PrintControlModel(app: app).setLight(on: true)
        lighting.setEnabled(true)
        report("RUNNING", .on)
        report("FINISH", .on)
        try await expect([.chamberLight(on: true)])
    }
}
