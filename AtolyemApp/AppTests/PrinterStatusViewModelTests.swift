import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class PrinterStatusViewModelTests: XCTestCase {
    func testDetailAndToneFollowMonitor() {
        let app = TestApp().model
        let status = PrinterStatusViewModel(app: app)
        XCTAssertEqual(status.detail, "Çevrimdışı")
        XCTAssertEqual(status.tone, .idle)
        var monitor = Fixture.monitor("RUNNING")
        monitor.data.mc_percent = 30
        app.monitor = monitor
        XCTAssertEqual(status.detail, StateLabel.printer("RUNNING").text + " · %30")
        XCTAssertEqual(status.tone, .live)
        app.monitor = Fixture.monitor("FINISH")
        XCTAssertEqual(status.detail, "Çevrimiçi")
        app.monitor = Fixture.monitor("IDLE", stale: true)
        XCTAssertEqual(status.detail, "Yanıt bekleniyor")
        XCTAssertEqual(status.tone, .waiting)
    }

    func testOpensConnectionScreen() {
        let status = PrinterStatusViewModel(app: TestApp().model)
        var routes: [AppRoute] = []
        status.onNavigate = { routes.append($0) }
        status.open()
        XCTAssertEqual(routes, [.tab(.connection)])
    }
}
