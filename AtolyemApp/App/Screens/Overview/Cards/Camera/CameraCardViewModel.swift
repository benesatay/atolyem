import Foundation
import CoreGraphics

@MainActor final class CameraCardViewModel: CardModel {
    private let app: AppModel

    init(app: AppModel) {
        self.app = app
        super.init(id: "camera")
        forward(app.camera.objectWillChange)
    }

    var isAvailable: Bool { app.camera.isOpen }
    var frame: CGImage? { app.camera.frame }
    var isRecording: Bool { app.camera.isRecording }
    /// Kare gelmeden A1 karesinin oranı (1536×1080) kullanılır; kart kare gelince boyut değiştirmez.
    var aspectRatio: CGFloat { frame.map { CGFloat($0.width) / CGFloat($0.height) } ?? 1536 / 1080 }
    var isWaiting: Bool { frame == nil && app.camera.problem == nil }
    var status: String? { app.camera.problem ?? (frame == nil ? "Kamera açılıyor…" : nil) }
}
