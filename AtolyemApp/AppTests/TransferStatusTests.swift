import XCTest
@testable import Atolyem

final class TransferStatusTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000)

    func testCounterNeverGoesBack() {
        var status = TransferStatus(total: 1_000, startedAt: start)
        status.advance(to: 600)
        status.advance(to: 200)
        XCTAssertEqual(status.bytes, 600)
        XCTAssertEqual(status.fraction, 0.6, accuracy: 0.0001)
    }

    func testFractionIsZeroForEmptyFileAndCapsAtOne() {
        var empty = TransferStatus(total: 0, startedAt: start)
        empty.advance(to: 10)
        XCTAssertEqual(empty.fraction, 0)
        var over = TransferStatus(total: 100, startedAt: start)
        over.advance(to: 150)
        XCTAssertEqual(over.fraction, 1)
    }

    func testSpeedAndRemainingTimeAppearOnlyAfterFirstSecond() {
        var status = TransferStatus(total: 10_000_000, startedAt: start)
        status.advance(to: 5_000_000)
        XCTAssertFalse(status.summary(now: start.addingTimeInterval(0.5)).contains("kaldı"))
        XCTAssertTrue(status.summary(now: start.addingTimeInterval(5)).contains("/sn"))
        XCTAssertTrue(status.summary(now: start.addingTimeInterval(5)).contains("kaldı"))
    }

    func testNoSpeedBeforeAnyByteArrives() {
        let status = TransferStatus(total: 10_000_000, startedAt: start)
        XCTAssertFalse(status.summary(now: start.addingTimeInterval(30)).contains("/sn"))
    }
}
