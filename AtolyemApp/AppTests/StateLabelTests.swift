import XCTest
@testable import Atolyem
@testable import AtolyemKit

final class StateLabelTests: XCTestCase {
    func testPrinterStatesHaveTurkishNames() {
        let names = ["RUNNING", "PREPARE", "PAUSE", "FINISH", "FAILED", "IDLE"].map { StateLabel.printer($0).text }
        XCTAssertEqual(names, ["Basılıyor", "Hazırlanıyor", "Duraklatıldı", "Bitti", "Yarıda kaldı", "Boşta"])
        XCTAssertEqual(StateLabel.printer(nil).text, "Bilinmiyor")
    }

    func testCancelledJobIsNeutral() {
        XCTAssertEqual(StateLabel.job(PrintJob.cancelledState), StateLabel(text: "İptal", tone: .neutral))
        XCTAssertEqual(StateLabel.job("FAILED").tone, .negative)
    }

    func testEveryVerdictHasLabel() {
        XCTAssertEqual(Verdict.allCases.map { StateLabel.verdict($0).text }, ["Beğendim", "Beğenmedim", "Başarısız"])
    }
}
