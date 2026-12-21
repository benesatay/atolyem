import XCTest
import ImageIO
import UniformTypeIdentifiers
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class CameraFeedTests: XCTestCase {
    private var test: TestApp!
    private var channel: FakeChannel!
    private var streams: CameraStreams!
    private var folder: URL!
    private let clock = Clock()

    override func setUp() async throws {
        test = TestApp()
        channel = FakeChannel()
        streams = CameraStreams()
        channel.onCamera = { [streams] in streams!.open() }
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("camera-feed-" + UUID().uuidString)
        TestLeftovers.add(folder: folder)
    }

    override func tearDown() async throws {
        test.tearDown()
        try? FileManager.default.removeItem(at: folder)
    }

    private func makeFeed(retry: Duration = .seconds(60)) -> CameraFeed {
        let clock = clock
        return CameraFeed(app: test.model, store: CameraFrameStore(root: folder), saveInterval: 10, retryDelay: retry, now: { clock.now })
    }

    private func connect(_ state: String) {
        test.model.channel = channel
        test.model.monitor = Fixture.monitor(state)
    }

    private func until(_ condition: () -> Bool) async throws {
        for _ in 0..<200 where !condition() { try await Task.sleep(nanoseconds: 5_000_000) }
    }

    private func savedFrames() -> [String] {
        let sessions = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return sessions.flatMap { session in
            ((try? FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent(session).path)) ?? []).map { session + "/" + $0 }
        }.sorted()
    }

    func testViewerOpensCameraAndLeavingClosesIt() async throws {
        let feed = makeFeed()
        connect("IDLE")
        XCTAssertEqual(channel.cameraOpens, 0, "izleyici ve baskı yokken kamera açılmaz")
        feed.addViewer()
        XCTAssertTrue(feed.isOpen)
        try await until { streams.count == 1 }
        streams.yield(Data([0, 1, 2]))
        streams.yield(CameraImages.jpeg)
        try await until { feed.frame != nil }
        XCTAssertEqual(feed.frame?.width, 4, "JPEG olmayan veri atlanır")
        XCTAssertFalse(feed.isRecording)

        feed.removeViewer()
        XCTAssertFalse(feed.isOpen)
        XCTAssertNil(feed.frame)
        try await until { streams.closed == 1 }
        XCTAssertEqual(streams.closed, 1, "kart kapanınca yazıcıdaki izleyici yeri bırakılır")
        XCTAssertEqual(savedFrames(), [], "baskı yokken kare kaydedilmez")
    }

    func testDisconnectedPrinterKeepsCameraClosed() {
        let feed = makeFeed()
        test.model.monitor = Fixture.monitor("IDLE")
        feed.addViewer()
        XCTAssertFalse(feed.isOpen, "bağlantı kanalı yokken açılmaz")
        test.model.channel = channel
        test.model.monitor.status = .error
        XCTAssertFalse(feed.isOpen, "yazıcı bağlı değilken açılmaz")
        XCTAssertEqual(channel.cameraOpens, 0)
    }

    func testRunningPrintRecordsFramesEveryTenSecondsWithoutViewer() async throws {
        let feed = makeFeed()
        clock.now = Date(timeIntervalSince1970: 1_000_000)
        connect("RUNNING")
        XCTAssertTrue(feed.isOpen, "baskı sürerken kart kapalı da olsa kamera açılır")
        XCTAssertTrue(feed.isRecording)
        // Uygulamanın kendi akışı da baskıda açılır; kareler iki akışa da gider.
        try await until { streams.count == 2 }
        for offset in [0.0, 5, 12] {
            clock.now = Date(timeIntervalSince1970: 1_000_000 + offset)
            streams.yield(CameraImages.jpeg)
            try await until { feed.frame != nil }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        try await until { savedFrames().count == 2 }
        let session = savedFrames().first.map { String($0.prefix { $0 != "/" }) } ?? ""
        XCTAssertEqual(savedFrames(), [session + "/000000.jpg", session + "/000012.jpg"], "5. saniyedeki kare aralığa girmediği için atlanır")
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent(savedFrames()[0])), CameraImages.jpeg)

        test.model.monitor.data.gcode_state = "PAUSE"
        clock.now = Date(timeIntervalSince1970: 1_000_030)
        streams.yield(CameraImages.jpeg)
        try await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertEqual(savedFrames().count, 2, "duraklatılmış baskının karesi kaydedilmez")
        XCTAssertTrue(feed.isOpen)

        test.model.monitor.data.gcode_state = "FINISH"
        XCTAssertFalse(feed.isOpen, "baskı bitince izleyici yoksa kamera kapanır")
        XCTAssertFalse(feed.isRecording)
    }

    func testErrorIsShownAndCameraReopensAfterDelay() async throws {
        let feed = makeFeed(retry: .milliseconds(10))
        connect("IDLE")
        feed.addViewer()
        try await until { streams.count == 1 }
        streams.fail(PrinterError.cameraRefused)
        try await until { feed.problem != nil }
        XCTAssertEqual(feed.problem, PrinterError.cameraRefused.localizedDescription)
        try await until { streams.count == 2 }
        XCTAssertEqual(streams.count, 2, "hata sonrası bekleyip yeniden bağlanır")
        streams.yield(CameraImages.jpeg)
        try await until { feed.frame != nil }
        XCTAssertNil(feed.problem, "yeni kare hatayı siler")
    }

    func testReconnectingPrinterReopensCameraOnNewSession() async throws {
        let feed = makeFeed()
        connect("IDLE")
        feed.addViewer()
        try await until { streams.count == 1 }
        test.model.disconnect()
        XCTAssertFalse(feed.isOpen)
        connect("IDLE")
        try await until { streams.count == 2 }
        XCTAssertTrue(feed.isOpen)
        try await until { streams.closed == 1 }
        XCTAssertEqual(streams.closed, 1)
    }

    func testFeedIsReleasedWhileStreaming() async throws {
        weak var released: CameraFeed?
        var feed: CameraFeed? = makeFeed()
        released = feed
        connect("IDLE")
        feed?.addViewer()
        try await until { streams.count == 1 }
        streams.yield(CameraImages.jpeg)
        try await until { feed?.frame != nil }
        feed = nil
        await Task.yield()
        XCTAssertNil(released)
        try await until { streams.closed == 1 }
        XCTAssertEqual(streams.closed, 1, "bırakılan akış yazıcı bağlantısını da kapatır")
    }
}

/// Testin saati; kaydetme aralığı gerçek zamanı beklemeden sınanır.
private final class Clock: @unchecked Sendable {
    var now = Date(timeIntervalSince1970: 0)
}

/// Sahte kanalın her kamera açılışında verdiği akışlar; kare bütün akışlara, hata son açılana gider.
final class CameraStreams: @unchecked Sendable {
    private let lock = NSLock()
    private var continuations: [AsyncThrowingStream<Data, Error>.Continuation] = []
    private var terminated = 0

    var count: Int { lock.withLock { continuations.count } }
    var closed: Int { lock.withLock { terminated } }

    func open() -> AsyncThrowingStream<Data, Error> {
        let (stream, continuation) = AsyncThrowingStream<Data, Error>.makeStream()
        continuation.onTermination = { [weak self] _ in self?.ended() }
        lock.withLock { continuations.append(continuation) }
        return stream
    }

    func yield(_ data: Data) { lock.withLock { continuations }.forEach { $0.yield(data) } }

    func fail(_ error: Error) { lock.withLock { continuations.last }?.finish(throwing: error) }

    private func ended() { lock.withLock { terminated += 1 } }
}

enum CameraImages {
    /// 4×4 gri JPEG.
    static let jpeg: Data = {
        let context = CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(),
                                bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        context.setFillColor(gray: 0.5, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }()
}
