import Foundation
import Combine
import AtolyemKit

@MainActor final class LibraryViewModel: ScreenModel {
    /// MakerWorld'deki bir koleksiyon ve aramaya uyan modelleri.
    struct Section: Identifiable {
        let name: String
        let cards: [ModelCardViewModel]
        var id: String { name }
        var countText: String { "\(cards.count) model" }
    }

    @Published var search = ""
    @Published private(set) var sections: [Section] = []
    @Published private(set) var isUpdating = false
    /// Koleksiyonlar sayfası tarayıcıda açıldı, dışa aktarım İndirilenler'de bekleniyor.
    @Published private(set) var awaitsExport = false
    private let source: MakerWorldCatalog
    private let poll: Duration
    private var updates: AnyCancellable?
    private var waiting: Task<Void, Never>?

    /// Dışa aktarım 2 sn arayla en çok 10 dk beklenir.
    init(app: AppModel, coordinator: (any Coordinator<AppRoute>)? = nil, source: MakerWorldCatalog = MakerWorldCatalog(), poll: Duration = .seconds(2)) {
        self.source = source; self.poll = poll
        super.init(app: app, coordinator: coordinator)
        // Katalog taşıma ve Güncelle ile sonradan değişir; `@Published` yeni değeri atanmadan önce yayar.
        updates = app.$models.dropFirst().removeDuplicates().sink { [weak self] in self?.show($0) }
    }

    /// Başlığın altındaki satır: model sayısı ve koleksiyon taramasının tarihi.
    var subtitle: String {
        let count = "\(app.models.count) model"
        guard let scanned = Self.datasetDateText(app.models.map(\.scanned).max() ?? "") else { return count }
        return count + " · koleksiyon taraması: \(scanned)"
    }

    /// Tarama tarihi bilinmiyorsa gösterilmez.
    private static func datasetDateText(_ value: String) -> String? {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: value) else { return nil }
        return date.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "tr_TR")))
    }

    func load() { show(app.models) }

    private func show(_ models: [CatalogModel]) {
        sections = Self.group(CatalogRules.search(models, query: search)).map { Section(name: $0.name, cards: $0.models.map { bind(ModelCardViewModel(model: $0)) }) }
    }

    func clearSearch() { search = "" }

    // MARK: - Güncelle

    /// Yeni dışa aktarım yoksa koleksiyonlar sayfası açılır ve dosya beklenir; koleksiyonlar uygulamaya kapalıdır (`MakerWorldCatalog`).
    // İş kuralı: docs/memory-bank/filament-products.md (FG-05).
    func update() async {
        guard !isUpdating else { return }
        if let export = source.latestExport(after: app.catalog.contents.exported) {
            cancelUpdate()
            return await apply(export)
        }
        guard coordinator?.open(ExternalLinks.makerWorldCollections(handle: app.catalog.contents.handle)) == true else {
            return show(error: "MakerWorld koleksiyonlar sayfası varsayılan tarayıcıda açılamadı.")
        }
        awaitsExport = true
        waiting?.cancel()
        waiting = Task { [weak self, poll] in
            for _ in 0..<300 {
                try? await Task.sleep(for: poll)
                guard let self, !Task.isCancelled else { return }
                if let export = source.latestExport(after: app.catalog.contents.exported) { return await apply(export) }
            }
            self?.awaitsExport = false
        }
    }

    func cancelUpdate() {
        waiting?.cancel()
        awaitsExport = false
    }

    func copyBookmarklet() {
        app.workspace.copy(MakerWorldCatalog.bookmarklet)
        showToast("Yer imi kodu kopyalandı")
    }

    /// Yalnız katalogda olmayan modellerin ayrıntısı MakerWorld'den okunur; bilinen modeller önceki ayrıntısını korur.
    /// Bekleyen görevin içinden de çağrılır; görevi iptal etmez, yoksa ayrıntı istekleri de iptal olur.
    private func apply(_ export: MakerWorldCatalog.Export) async {
        awaitsExport = false
        isUpdating = true
        defer { isUpdating = false }
        let known = Set(app.models.map(\.id))
        var fresh: [String] = []
        for design in export.collections.flatMap(\.designs) where !known.contains(design.id) && !fresh.contains(design.id) { fresh.append(design.id) }
        let details = await source.details(for: fresh)
        do {
            let models = try CatalogRules.refresh(app.models, collections: export.collections, details: details, day: Self.day.string(from: Date()))
            try app.catalog.save {
                $0.models = models; $0.exported = export.exported
                if !export.handle.isEmpty { $0.handle = export.handle }
            }
            showToast("Koleksiyonlar güncellendi: \(models.count) model")
        } catch let error as ArchiveError {
            show(error: error.message)
        } catch {
            show(error: error.localizedDescription)
        }
    }

    private static let day: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    /// Birden çok koleksiyondaki model her birinde görünür; bölümler büyükten küçüğe, eşitlikte ada göre sıralanır.
    static func group(_ models: [CatalogModel]) -> [(name: String, models: [CatalogModel])] {
        var groups: [String: [CatalogModel]] = [:]
        for model in models {
            for name in model.collections.isEmpty ? [uncollected] : Array(Set(model.collections)) { groups[name, default: []].append(model) }
        }
        return groups.map { (name: $0.key, models: $0.value) }.sorted {
            $0.models.count != $1.models.count ? $0.models.count > $1.models.count : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    static let uncollected = "Koleksiyonsuz"
}
