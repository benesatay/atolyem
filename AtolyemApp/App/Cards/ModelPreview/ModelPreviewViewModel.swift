import Foundation
import AtolyemKit

/// Sürümün 3MF'indeki modeller plakalarına yerleşmiş halde; dosya bir kez arka planda okunur, plaka seçimi burada tutulur.
@MainActor final class ModelPreviewViewModel: CardModel {
    typealias Reader = @Sendable () async throws -> ModelScene

    enum State: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    @Published private(set) var state = State.idle
    @Published private(set) var plate: Int?
    @Published private(set) var scene: ModelPlateScene?
    private(set) var plateNumbers: [Int] = []
    private var plates: [Int: ModelPlateScene] = [:]
    private var bed = SIMD2<Float>(256, 256)
    private let read: Reader
    private var loads = 0

    init(versionID: String, read: @escaping Reader) {
        self.read = read
        super.init(id: versionID)
    }

    convenience init(version: ArchiveVersion, app: AppModel) {
        let id = version.id
        self.init(versionID: id) { try await Self.scene(id: id, app: app) }
    }

    /// Proje dosyası önce denenir; ağı yoksa (dışarıda dilimlenip eklenen sürüm) dilimlenmiş dosyanın içindeki ağ okunur.
    nonisolated static func scene(id: String, app: AppModel) async throws -> ModelScene {
        var fallback: ModelScene?, failure: Error?
        for sliced in [false, true] {
            do {
                let path = try await app.archive { try $0.verifiedFile(id, sliced: sliced) }
                let scene = try await Task.detached(priority: .userInitiated) { try ThreeMF.modelScene(path) }.value
                if !scene.plates.isEmpty { return scene }
                fallback = fallback ?? scene
            } catch {
                failure = failure ?? error
            }
        }
        if let fallback { return fallback }
        throw failure ?? ArchiveError("Model okunamadı.")
    }

    var message: String? {
        guard state == .loaded else { return nil }
        if plateNumbers.isEmpty { return "Bu sürümün dosyasında model yok." }
        if scene?.parts.isEmpty != false { return "Bu plakada model yok." }
        return nil
    }

    var accessibilityLabel: String {
        guard let scene, !scene.parts.isEmpty else { return "Model önizlemesi" }
        return "Plaka \(scene.plate) modeli, \(scene.parts.count) parça"
    }

    /// Dosya bir kez okunur; plaka seçilmediyse modeli olan ilk plaka gösterilir.
    func load() async {
        guard state == .idle || isFailed else { return }
        loads += 1
        let load = loads
        state = .loading
        do {
            let model = try await read()
            let plates = await Task.detached { ModelPlateScene.plates(model, id: load) }.value
            guard loads == load else { return }
            self.plates = plates
            plateNumbers = plates.keys.sorted()
            bed = model.bed
            state = .loaded
            apply(plate ?? plateNumbers.first ?? 1)
        } catch {
            guard loads == load else { return }
            state = .failed(ArchiveError.describe(error))
        }
    }

    func show(plate: Int) {
        if state == .loaded { apply(plate) } else { self.plate = plate }
    }

    private func apply(_ plate: Int) {
        self.plate = plate
        scene = plates[plate] ?? .empty(plate: plate, bed: bed, id: loads)
    }

    private var isFailed: Bool {
        if case .failed = state { return true }
        return false
    }
}
