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
