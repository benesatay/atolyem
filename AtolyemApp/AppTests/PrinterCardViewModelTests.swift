import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class PrinterCardViewModelTests: XCTestCase {
    private var test: TestApp!
    private var card: PrinterCardViewModel!
    private var channel: FakeChannel!

    override func setUp() async throws {
        test = TestApp()
        channel = FakeChannel()
        card = PrinterCardViewModel(app: test.model, control: PrintControlModel(app: test.model), catalog: FilamentCatalog(directory: FileManager.default.temporaryDirectory))
    }

    func testAsksToConnectWithoutReport() {
        XCTAssertFalse(card.isConnected)
        XCTAssertTrue(card.needsConnection)
        XCTAssertEqual(card.connection, "Bağlı değil")
        var routes: [AppRoute] = []
        card.onNavigate = { routes.append($0) }
        card.connect()
        XCTAssertEqual(routes, [.tab(.connection)])
    }

    func testRunningPrintShowsProgressAndPauses() async {
        var monitor = Fixture.monitor("RUNNING")
        monitor.data.subtask_name = "Kapı kolu"
        monitor.data.mc_percent = 42
        monitor.data.nozzle_temper = 220.4
        test.model.monitor = monitor
        test.model.channel = channel
        XCTAssertTrue(card.isPrinting)
        XCTAssertFalse(card.needsConnection)
        XCTAssertEqual(card.jobName, "Kapı kolu")
        XCTAssertEqual(card.percentText, "%42")
        XCTAssertNil(card.layerText)
        test.model.monitor.data.layer_num = 12
        test.model.monitor.data.total_layer_num = 120
        XCTAssertEqual(card.layerText, "Katman 12/120")
        XCTAssertEqual(card.nozzle, "220°")
        XCTAssertEqual(card.bed, "–")
        XCTAssertFalse(card.isPaused)
        XCTAssertTrue(card.canPause)
        await card.pause()
        XCTAssertEqual(channel.commands, [.pause])
    }

    func testManualLightFollowsPrinterWithCameraClosedWhileIdle() async {
        test.model.channel = channel
        test.model.monitor = Fixture.monitor("IDLE")
        XCTAssertNil(card.lightOn)
        await card.setLight(on: true)
        test.model.monitor.data.chamberLight = .off
        XCTAssertEqual(card.lightOn, false)
        XCTAssertTrue(channel.commands.isEmpty)
        await card.setLight(on: true)
        XCTAssertEqual(card.lightOn, false)
        test.model.monitor.data.chamberLight = .on
        XCTAssertEqual(card.lightOn, true)
        await card.setLight(on: false)
        XCTAssertEqual(channel.commands, [.chamberLight(on: true), .chamberLight(on: false)])
        XCTAssertFalse(test.model.camera.isOpen)
        XCTAssertEqual(channel.cameraOpens, 0)
    }

    func testLightRequiresFreshConnection() async {
        test.model.channel = channel
        test.model.monitor = Fixture.monitor("IDLE", stale: true)
        test.model.monitor.data.chamberLight = .on
        XCTAssertNil(card.lightOn)
        await card.setLight(on: false)
        test.model.monitor.stale = false
        test.model.monitor.status = .disconnected
        XCTAssertNil(card.lightOn)
        await card.setLight(on: false)
        XCTAssertTrue(channel.commands.isEmpty)
    }

    func testLightFailureDuringPrintingKeepsControlsAndActualState() async {
        test.model.channel = channel
        test.model.monitor = Fixture.monitor("RUNNING")
        test.model.monitor.data.chamberLight = .on
        channel.sendError = PrinterError.commandRejected
        await card.setLight(on: false)
        XCTAssertEqual(test.model.feedback.error, PrinterError.commandRejected.errorDescription)
        XCTAssertEqual(card.lightOn, true)
        XCTAssertFalse(card.changingLight)
        XCTAssertTrue(card.canStop)
        channel.sendError = nil
        await card.setLight(on: false)
        XCTAssertEqual(channel.commands, [.chamberLight(on: false)])
    }

    func testStopAsksForConfirmation() async {
        test.model.monitor = Fixture.monitor("PAUSE")
        test.model.channel = channel
        XCTAssertTrue(card.isPaused)
        card.requestStop()
        XCTAssertTrue(card.confirmingStop)
        await card.confirmStop()
        XCTAssertEqual(channel.commands, [.stop])
    }

    func testSpoolNameComesFromPrinterReport() {
        var monitor = Fixture.monitor("IDLE")
        var spool = PrinterSpool()
        spool.tray_type = "PLA"
        spool.tray_color = "C0C0C0FF"
        monitor.data.vt_tray = spool
        test.model.monitor = monitor
        XCTAssertEqual(card.spoolName, "PLA")
        XCTAssertEqual(card.spoolHex, "C0C0C0FF")
    }
}
