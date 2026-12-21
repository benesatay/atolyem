import Foundation
import Combine

/// Kart view model'lerinin tabanı. Kart gezinmeyi, bağlantı açmayı ve bildirimi bu closure'larla ister;
/// ekran view model'i kartı kurarken `ScreenModel.bind` ile bağlar.
@MainActor class CardModel: ObservableObject, Identifiable {
    let id: String
    var onNavigate: ((AppRoute) -> Void)?
    var onOpenURL: ((URL) -> Void)?
    var onToast: ((String) -> Void)?
    private var forwarding: [AnyCancellable] = []

    init(id: String) {
        self.id = id
    }

    /// Kartın gösterdiği değer başka bir modelden türüyorsa onun değişikliği kartı da yeniden çizer.
    func forward(_ publisher: ObservableObjectPublisher) {
        publisher.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &forwarding)
    }
}
