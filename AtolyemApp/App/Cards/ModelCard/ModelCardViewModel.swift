import Foundation
import AtolyemKit

/// Koleksiyon ve öneri ızgaralarındaki model kartı; dokununca model sayfası açılır.
@MainActor final class ModelCardViewModel: CardModel {
    let model: CatalogModel
    let badge: String?
    /// Kapak bulunana kadar ya da hiç yoksa `nil`; view küp simgesi çizer.
    @Published private(set) var cover: URL?
    private let loadCover: (String) async -> URL?

    init(model: CatalogModel, badge: String? = nil, loadCover: @escaping (String) async -> URL? = { await CoverLoader.shared.cover(for: $0) }) {
        self.model = model
        self.badge = badge
        self.loadCover = loadCover
        super.init(id: model.id)
    }

    var name: String { model.name }
    var detail: String { [model.creator, model.durationText].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }
    var categories: String { model.categoryText }

    func load() async { cover = await loadCover(model.id) }

    func select() { onNavigate?(.sheet(.modelDetail(model))) }
}
