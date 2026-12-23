import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class CameraCardViewModelTests: XCTestCase {
    private var test: TestApp!

    override func setUp() async throws {
        test = TestApp()
    }

    override func tearDown() async throws {
        test.tearDown()
    }

    func testCardFollowsPrintWhileOverviewStaysOpen() async throws {
        let channel = FakeChannel(), streams = CameraStreams()
        channel.onCamera = { streams.open() }
        let card = CameraCardViewModel(app: test.model)
        XCTAssertFalse(card.isAvailable)
        test.model.channel = channel
        test.model.monitor = Fixture.monitor("IDLE")
        XCTAssertFalse(card.isAvailable)
        test.model.monitor = Fixture.monitor("RUNNING")
        XCTAssertTrue(card.isAvailable)
        XCTAssertEqual(card.status, "Kamera açılıyor…")
        XCTAssertTrue(card.isWaiting)
        XCTAssertEqual(card.aspectRatio, 1536 / 1080, accuracy: 0.001)

        XCTAssertTrue(test.model.camera.isOpen)
        for _ in 0..<200 where streams.count == 0 { try await Task.sleep(nanoseconds: 5_000_000) }
        streams.yield(CameraImages.jpeg)
        for _ in 0..<200 where card.frame == nil { try await Task.sleep(nanoseconds: 5_000_000) }
        XCTAssertNotNil(card.frame)
        XCTAssertNil(card.status)
        XCTAssertEqual(card.aspectRatio, 1, accuracy: 0.001, "oran gelen kareden okunur")
        XCTAssertTrue(card.isRecording)

        test.model.monitor = Fixture.monitor("FINISH")
        XCTAssertFalse(card.isAvailable)
        XCTAssertFalse(card.isRecording)
        XCTAssertNil(card.frame)
        for _ in 0..<200 where streams.closed == 0 { try await Task.sleep(nanoseconds: 5_000_000) }
        XCTAssertEqual(streams.closed, 1)
    }

    func testCameraErrorIsTheCardStatus() async throws {
        let channel = FakeChannel()
        channel.onCamera = { throw PrinterError.missingCode }
        let card = CameraCardViewModel(app: test.model)
        test.model.channel = channel
        test.model.monitor = Fixture.monitor("RUNNING")
        for _ in 0..<200 where card.status == "Kamera açılıyor…" { try await Task.sleep(nanoseconds: 5_000_000) }
        XCTAssertEqual(card.status, PrinterError.missingCode.localizedDescription)
        XCTAssertFalse(card.isWaiting)
        test.model.monitor = Fixture.monitor("FAILED")
        XCTAssertFalse(card.isAvailable)
        XCTAssertNil(test.model.camera.problem)
    }
}
