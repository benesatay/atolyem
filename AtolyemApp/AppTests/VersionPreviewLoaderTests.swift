import XCTest
@testable import Atolyem

final class VersionPreviewLoaderTests: XCTestCase {
    private actor Reads {
        var count = 0
        func next(_ data: Data?) -> Data? { count += 1; return data }
    }

    func testCachesDecodedThumbnailAndRetriesInvalidData() async {
        let loader = VersionPreviewLoader()
        let reads = Reads()
        let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=")!
        let first = await loader.preview(key: "valid") { await reads.next(png) }
        let second = await loader.preview(key: "valid") { await reads.next(nil) }
        XCTAssertNotNil(first)
        XCTAssertEqual(first, second)
        let count = await reads.count
        XCTAssertEqual(count, 1)
        let invalid = await loader.preview(key: "bad") { Data([1, 2, 3]) }
        XCTAssertNil(invalid)
        let retry = await loader.preview(key: "bad") { png }
        XCTAssertNotNil(retry)
    }
    func testCostLimitDropsTheLeastRecentlyUsedPreview() async {
        let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=")!
        let cost = await VersionPreviewLoader().preview(key: "probe") { png }.map { $0.bytesPerRow * $0.height } ?? 0
        let loader = VersionPreviewLoader(costLimit: cost * 2)
        let reads = Reads()
        for key in ["a", "b"] { _ = await loader.preview(key: key) { await reads.next(png) } }
        _ = await loader.preview(key: "a") { await reads.next(png) }
        _ = await loader.preview(key: "c") { await reads.next(png) }
        _ = await loader.preview(key: "a") { await reads.next(png) }
        _ = await loader.preview(key: "b") { await reads.next(png) }
        let count = await reads.count
        XCTAssertEqual(count, 4, "a yakın zamanda kullanıldığı için kalmalı, b atılıp yeniden okunmalı")
    }

}
