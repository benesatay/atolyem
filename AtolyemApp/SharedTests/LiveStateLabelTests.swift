import XCTest
@testable import AtolyemKit
@testable import Atolyem

final class LiveStateLabelTests: XCTestCase {
    func testFinishedPrintOnConnectedPrinterReadsAsOnline() {
        XCTAssertEqual(StateLabel.live(Fixture.monitor("FINISH")).text, "Çevrimiçi")
        XCTAssertEqual(StateLabel.live(Fixture.monitor("FAILED")).text, "Çevrimiçi")
        XCTAssertEqual(StateLabel.live(Fixture.monitor(nil)).text, "Çevrimiçi")
    }

    func testRunningPrintKeepsItsState() {
        XCTAssertEqual(StateLabel.live(Fixture.monitor("RUNNING")), StateLabel.printer("RUNNING"))
        XCTAssertEqual(StateLabel.live(Fixture.monitor("PAUSE")), StateLabel.printer("PAUSE"))
    }

    func testConnectionStatesAreNamed() {
        var monitor = Fixture.monitor("FINISH")
        let texts = [MonitorState.Status.disconnected, .connecting, .error].map { status in
            monitor.status = status
            return StateLabel.live(monitor).text
        }
        XCTAssertEqual(texts, ["Çevrimdışı", "Bağlanıyor", "Erişilemiyor"])
        XCTAssertEqual(StateLabel.live(Fixture.monitor("RUNNING", stale: true)).text, "Yanıt bekleniyor")
    }
}
