import Foundation
import AtolyemKit

/// Plakanın katman önizlemesi: G-code arka planda akış halinde okunur, katman ve tür seçimi burada tutulur.
@MainActor final class ToolpathPreviewViewModel: CardModel {
    typealias Reader = @Sendable (_ plate: Int, _ progress: @escaping @Sendable (Double) -> Void) async throws -> Toolpath

    enum State: Equatable {
        case idle
        case loading(plate: Int, fraction: Double)
        case loaded
        case failed(String)
    }

    struct LegendItem: Identifiable, Equatable {
        let feature: Toolpath.Feature
        let name: String
        let isVisible: Bool
        var id: UInt8 { feature.rawValue }
    }

    @Published private(set) var state = State.idle
    @Published private(set) var scene: ToolpathScene?
    @Published private(set) var topLayer = 0
    @Published private(set) var hidden: Set<Toolpath.Feature> = []
    @Published private(set) var onlyTopLayer = false
    @Published private var printerLayer: Int?
    var hasPrinterLayer: Bool { printerLayer != nil }
    private var liveIndex: Int? { printerLayer.map { boundedIndex($0 - 1) } }
    var canReturnToLive: Bool { liveIndex.map { $0 != topLayer } ?? false }
    private let read: Reader
    private var task: Task<Void, Never>?
    private var loads = 0

    init(versionID: String, read: @escaping Reader) {
        self.read = read
        super.init(id: versionID)
    }

    convenience init(version: ArchiveVersion, app: AppModel) { self.init(versionID: version.id, app: app) }

    convenience init(versionID id: String, app: AppModel) {
        self.init(versionID: id) { plate, progress in
            let path = try await app.archive { try $0.verifiedFile(id, sliced: true) }
            let parse = Task.detached(priority: .userInitiated) { try ThreeMF.toolpath(path, plate: plate, progress: progress) }
            return try await withTaskCancellationHandler { try await parse.value } onCancel: { parse.cancel() }
        }
    }

    deinit { task?.cancel() }

    var plate: Int? {
        if case .loading(let plate, _) = state { return plate }
        return scene?.plate
    }
    private var isFailed: Bool {
        if case .failed = state { return true }
        return false
    }
    var layerCount: Int { scene?.toolpath.layers.count ?? 0 }
    var layerLabel: String {
        guard let layer = scene?.toolpath.layers[safe: topLayer] else { return "" }
        let height = layer.z.formatted(.number.precision(.fractionLength(2)).locale(Locale(identifier: "tr_TR")))
        return "Katman \(topLayer + 1) / \(layerCount) · \(height) mm"
    }
    var legend: [LegendItem] {
        Toolpath.Feature.allCases.filter { scene?.toolpath.features.contains($0) == true }
            .map { LegendItem(feature: $0, name: ToolpathPalette.name($0), isVisible: !hidden.contains($0)) }
    }

    /// Plaka değişince önceki okuma iptal edilir; aynı plaka yeniden okunmaz.
    func show(plate: Int) {
        if plate == self.plate, state != .idle, !isFailed { return }
        task?.cancel()
        loads += 1
        let load = loads, read = read
        state = .loading(plate: plate, fraction: 0)
        task = Task { [weak self] in
            do {
                let toolpath = try await read(plate) { fraction in
                    Task { @MainActor [weak self] in self?.progress(fraction, load: load) }
                }
                let scene = await Task.detached { ToolpathScene(id: load, plate: plate, toolpath: toolpath) }.value
                guard let self, self.loads == load, !Task.isCancelled else { return }
                self.scene = scene
                self.topLayer = self.liveIndex ?? max(self.layerCount - 1, 0)
                self.state = .loaded
            } catch is CancellationError {
            } catch {
                guard let self, self.loads == load else { return }
                self.state = .failed(ArchiveError.describe(error))
            }
        }
    }

    private func progress(_ fraction: Double, load: Int) {
        guard loads == load, case .loading(let plate, _) = state else { return }
        state = .loading(plate: plate, fraction: fraction)
    }

    /// Katman değişmedikçe bir şey yapmaz; rapor saniyede birkaç kez gelir, katman dakikada birkaç kez değişir.
    func follow(layer: Int) {
        guard layer != printerLayer else { return }
        let keepSelection = canReturnToLive
        printerLayer = layer
        if !keepSelection { returnToLive() }
    }

    func returnToLive() {
        if let liveIndex { topLayer = liveIndex }
    }

    private func boundedIndex(_ value: Int) -> Int { min(max(value, 0), max(layerCount - 1, 0)) }
    func setTopLayer(_ value: Int) { topLayer = boundedIndex(value) }
    func setOnlyTopLayer(_ value: Bool) { onlyTopLayer = value }

    func toggle(_ feature: Toolpath.Feature) {
        if hidden.contains(feature) { hidden.remove(feature) } else { hidden.insert(feature) }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
