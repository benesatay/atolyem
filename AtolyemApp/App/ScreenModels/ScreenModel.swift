import Foundation
import Combine

/// Ekran view model'lerinin tabanı. Uygulama geneli state `app`'tir; değiştikçe ekran da yeniden çizilir.
/// Yükleme durumu, toast ve hata `app`'in ortak kanallarından gelir; ekran kendi kopyasını tutmaz.
@MainActor class ScreenModel: ObservableObject {
    let app: AppModel
    weak var coordinator: (any Coordinator<AppRoute>)?
    private var forwarding: [AnyCancellable] = []

    init(app: AppModel, coordinator: (any Coordinator<AppRoute>)? = nil) {
        self.app = app
        self.coordinator = coordinator
        forward(app.objectWillChange)
    }

    var isBusy: Bool { app.busy }

    /// Başka bir modelin değişikliği bu ekranın türetilmiş state'ini de değiştirir.
    func forward(_ publisher: ObservableObjectPublisher) {
        publisher.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &forwarding)
    }

    func show(error: String) { app.feedback.show(error: error) }

    func showToast(_ text: String, info: Bool = false) { app.feedback.showToast(text, info: info) }

    func open(_ url: URL) {
        if coordinator?.open(url) == false { show(error: "Model bağlantısı varsayılan tarayıcıda açılamadı.") }
    }

    /// Kartın ortak closure'larını bu ekrana bağlar.
    func bind<Card: CardModel>(_ card: Card) -> Card {
        card.onNavigate = { [weak self] in self?.coordinator?.show($0) }
        card.onOpenURL = { [weak self] in self?.open($0) }
        card.onToast = { [weak self] in self?.showToast($0) }
        return card
    }
}
