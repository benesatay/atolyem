import Foundation
import CoreGraphics

/// Genel bakıştaki kamera kartı: görünürken yazıcı kamerasını açık tutar, son kareyi ve kayıt durumunu gösterir.
@MainActor final class CameraCardViewModel: CardModel {
    private let app: AppModel
    private var watching = false

    init(app: AppModel) {
        self.app = app
        super.init(id: "camera")
        forward(app.camera.objectWillChange)
    }

    var isAvailable: Bool { app.monitor.status == .connected }
    var frame: CGImage? { app.camera.frame }
    var isRecording: Bool { app.camera.isRecording }
    /// Kare gelmeden A1 karesinin oranı (1536×1080) kullanılır; kart kare gelince boyut değiştirmez.
    var aspectRatio: CGFloat { frame.map { CGFloat($0.width) / CGFloat($0.height) } ?? 1536 / 1080 }
    var isWaiting: Bool { frame == nil && app.camera.problem == nil }
    var status: String? { app.camera.problem ?? (frame == nil ? "Kamera açılıyor…" : nil) }

    /// Görünüm birden çok kez görünür olsa da izleyici bir kez sayılır.
    func appear() {
        guard !watching else { return }
        watching = true
        app.camera.addViewer()
    }

    func disappear() {
        guard watching else { return }
        watching = false
        app.camera.removeViewer()
    }
}
