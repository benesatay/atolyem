import Foundation
import ImageIO
import AtolyemKit

/// Sürümün plakaları: Studio'nun dilimde çizdiği görüntü, ad, süre, gram ve yuvalar. Dosya arşivdeki özetiyle eşleşmezse okunmaz.
@MainActor final class PlateGalleryViewModel: CardModel {
    struct Plate: Identifiable, Equatable {
        struct Filament: Equatable, Hashable {
            let label: String
            /// `RRGGBB`; dosyada renk yoksa `nil`.
            let hex: String?
        }

        let number: Int
        let title: String
        let detail: String
        let filaments: [Filament]
        let image: CGImage?
        var id: Int { number }
    }

    enum State: Equatable {
        case loading
        case loaded([Plate])
        case failed(String)
    }

    @Published private(set) var state = State.loading
    private let read: @Sendable () async throws -> [PlatePreview]
    private var didLoad = false

    init(versionID: String, read: @escaping @Sendable () async throws -> [PlatePreview]) {
        self.read = read
        super.init(id: versionID)
    }

    convenience init(version: ArchiveVersion, app: AppModel) {
        let id = version.id
        self.init(versionID: id) { try await app.archive { try ThreeMF.platePreviews($0.verifiedFile(id, sliced: true)) } }
    }

    var plates: [Plate] {
        if case .loaded(let plates) = state { return plates }
        return []
    }

    func load() async {
        guard !didLoad else { return }
        didLoad = true
        do {
            let previews = try await read()
            let plates = await Task.detached { previews.map(Self.plate) }.value
            state = .loaded(plates)
        } catch {
            state = .failed(ArchiveError.describe(error))
        }
    }

    nonisolated static func plate(_ preview: PlatePreview) -> Plate {
        var detail = [preview.seconds.map(duration) ?? "Süre yok"]
        if let grams = preview.grams { detail.append(Self.grams(grams)) }
        let filaments = preview.filaments.map { slot in
            Plate.Filament(label: (["Yuva \(slot.slot)", slot.type] + [slot.grams.map(grams)].compactMap { $0 }).filter { !$0.isEmpty }.joined(separator: " · "),
                           hex: slot.color.isEmpty ? nil : String(slot.color.dropFirst()))
        }
        return Plate(number: preview.number, title: preview.title, detail: detail.joined(separator: " · "), filaments: filaments,
                     image: preview.image.flatMap(decode))
    }

    nonisolated private static func duration(_ seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated).locale(Locale(identifier: "tr_TR")))
    }

    nonisolated private static func grams(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "tr_TR"))) + " g"
    }

    nonisolated private static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }
}
