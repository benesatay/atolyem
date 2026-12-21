import Foundation
import AtolyemKit

@MainActor final class ModelDetailViewModel: ScreenModel {
    let item: CatalogModel
    @Published private(set) var profiles: [String] = []
    @Published private(set) var description = ""

    init(item: CatalogModel, app: AppModel, coordinator: (any Coordinator<AppRoute>)? = nil) {
        self.item = item
        super.init(app: app, coordinator: coordinator)
    }

    var sourceURL: URL? { item.makerWorldURL }
    var detail: String { [item.creator, item.durationText].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }

    func load() {
        app.workspace.launchStudioInBackground()
        profiles = item.profiles
        description = item.description
    }

    func copyLink() {
        app.workspace.copy(item.url)
        showToast("Bağlantı kopyalandı")
    }

    func openInBrowser() {
        if let sourceURL { open(sourceURL) }
    }

    /// Geri bildirim kaydedildiyse `true`; sheet ancak o zaman kapanır.
    func reject() async -> Bool {
        guard await record("rejected") else { return false }
        showToast("Model bir daha önerilmeyecek")
        return true
    }

    /// Sayfanın "Open in Bambu Studio" bağlantısını Studio'ya verir. Modeli Studio'da açmak seçimin kendisidir;
    /// ayrı bir "seç" adımı yoktur.
    func openInStudio(_ link: URL) async {
        guard coordinator?.open(link) == true else {
            return show(error: "Bambu Studio bağlantıyı açamadı. Studio'nun /Applications altında kurulu olduğunu kontrol et.")
        }
        if await record("selected") {
            showToast("Bambu Studio’da açılıyor")
        }
    }

    /// Geri bildirim kayıtlara yazıldıysa `true`; model tekrar önerilmez.
    private func record(_ event: String) async -> Bool {
        let item: CatalogFeedback
        do { item = try CatalogRules.feedback(modelID: self.item.id, event: event, models: app.models) } catch {
            show(error: ArchiveError.describe(error))
            return false
        }
        do { try await app.data.write(modelFeedback: [item]) } catch {
            show(error: "Geri bildirim kaydedilemedi: " + AppFailure.describe(error))
            return false
        }
        return true
    }

    /// Giriş Atölyem'de yapılmaz: model sayfası oturumun açık olduğu varsayılan tarayıcıda açılır.
    func signInNeeded(page: URL?) {
        guard let page = page ?? sourceURL else { return }
        guard coordinator?.open(page) == true else { return show(error: "MakerWorld giriş sayfası varsayılan tarayıcıda açılamadı.") }
        showToast("Giriş için MakerWorld tarayıcıda açıldı", info: true)
    }
}
