import XCTest
@testable import Atolyem

final class CameraFrameStoreTests: XCTestCase {
    private var folder: URL!

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("camera-store-" + UUID().uuidString)
        TestLeftovers.add(folder: folder)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func sessions() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    func testFramesAreNamedBySecondsSincePrintStart() async throws {
        let store = CameraFrameStore(root: folder)
        let start = Date(timeIntervalSince1970: 1_000_000)
        await store.write(Data([1]), started: start, at: start.addingTimeInterval(75.6))
        let session = try XCTUnwrap(sessions().first)
        XCTAssertEqual(session.count, "yyyy-MM-dd-HHmmss".count)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent(session).path), ["000075.jpg"])
    }

    func testNewPrintRemovesOldestPrintsOverLimitButKeepsCurrent() async throws {
        let store = CameraFrameStore(root: folder, limit: 250)
        let day = Date(timeIntervalSince1970: 1_000_000)
        let starts = (0..<4).map { day.addingTimeInterval(Double($0) * 3600) }
        for start in starts.prefix(3) {
            await store.write(Data(count: 100), started: start, at: start)
        }
        XCTAssertEqual(sessions().count, 3, "sınır yeni baskı açılınca uygulanır; önceki üç baskı 300 bayt tutar")
        let before = sessions()
        await store.write(Data(count: 100), started: starts[3], at: starts[3])
        XCTAssertEqual(sessions().count, 3)
        XCTAssertEqual(Array(sessions().prefix(2)), Array(before.dropFirst()), "toplam 250 baytın altına inene kadar yalnız en eski baskı silinir")
    }
}
