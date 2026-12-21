import Foundation
import Combine
import ImageIO
import AtolyemKit

/// Yazıcı kamerasının akışı: kamera kartı görünürken ya da baskı sürerken açık kalır. Baskı sırasında kareler aralıklı
/// olarak `CameraFrameStore`'a yazılır; yazıcı aynı anda az izleyiciye izin verdiği için başka zaman bağlantı tutulmaz.
@MainActor final class CameraFeed: ObservableObject {
    @Published private(set) var frame: CGImage?
    /// Son bağlantı hatası; yeni kare gelince silinir.
    @Published private(set) var problem: String?
    @Published private(set) var isOpen = false
    @Published private(set) var isRecording = false
    private weak var app: AppModel?
    private let store: CameraFrameStore
    private let saveInterval: TimeInterval
    private let retryDelay: Duration
    private let now: () -> Date
    private var viewers = 0
    private var monitor = MonitorState.disconnected
    private var streamSession: UUID?
    private var stream: Task<Void, Never>?
    private var printStarted: Date?
    private var lastSaved: Date?
    private var updates: AnyCancellable?

    init(app: AppModel, store: CameraFrameStore, saveInterval: TimeInterval = 10, retryDelay: Duration = .seconds(15),
         now: @escaping () -> Date = Date.init) {
        self.app = app
        self.store = store
        self.saveInterval = saveInterval
        self.retryDelay = retryDelay
        self.now = now
        // `@Published` yeni değeri atanmadan önce yayar; durum `app.monitor`'dan değil gelen değerden okunur.
        updates = app.$monitor.sink { [weak self] in self?.update($0) }
    }

    deinit { stream?.cancel() }

    func addViewer() {
        viewers += 1
        update(monitor)
    }

    func removeViewer() {
        viewers = max(0, viewers - 1)
        update(monitor)
    }

    private func update(_ next: MonitorState) {
        monitor = next
        let state = next.data.gcode_state ?? ""
        if state == "RUNNING", printStarted == nil { printStarted = now() }
        if JobState.sendable.contains(state) { printStarted = nil; lastSaved = nil }
        if isRecording != (printStarted != nil) { isRecording = printStarted != nil }
        let channel = next.status == .connected ? app?.channel : nil
        let wanted = channel != nil && (viewers > 0 || JobState.stoppable.contains(state))
        // Yeniden bağlanınca eski oturumun akışı yeni yazıcı bilgisiyle açılmaz.
        if stream != nil, !wanted || streamSession != app?.printerSession { close() }
        if wanted, stream == nil, let channel, let session = app?.printerSession { open(channel, session: session) }
    }

    private func open(_ channel: any PrinterChannel, session: UUID) {
        streamSession = session
        isOpen = true
        let delay = retryDelay
        stream = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    for try await jpeg in try channel.cameraFrames() {
                        guard !Task.isCancelled else { return }
                        self?.received(jpeg)
                    }
                } catch {
                    guard !Task.isCancelled else { return }
                    self?.problem = error.localizedDescription
                }
                try? await Task.sleep(for: delay)
            }
        }
    }

    private func close() {
        stream?.cancel()
        stream = nil
        streamSession = nil
        isOpen = false
        frame = nil
    }

    private func received(_ jpeg: Data) {
        guard let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return }
        frame = image
        if problem != nil { problem = nil }
        guard let started = printStarted, monitor.data.gcode_state == "RUNNING" else { return }
        let time = now()
        if let lastSaved, time.timeIntervalSince(lastSaved) < saveInterval { return }
        lastSaved = time
        let store = store
        Task { await store.write(jpeg, started: started, at: time) }
    }
}
