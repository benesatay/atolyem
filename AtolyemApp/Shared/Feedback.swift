import Foundation

/// Uygulama genelinde tek hata penceresi ve tek toast; view model'ler `ScreenModel` üzerinden yazar. Toast'u
/// çizen view onu VoiceOver'a da okur: kök view.
@MainActor final class Feedback: ObservableObject {
    struct Toast: Equatable {
        let text: String
        let isInfo: Bool
    }

    static let toastDuration: Duration = .seconds(3)
    static let busyText = "Başka bir işlem sürüyor; bitince yeniden dene"

    @Published private(set) var error: String?
    /// Hatayı çözen sistem ayarı; varsa hata penceresinde açılır.
    @Published private(set) var errorSettings: URL?
    /// Ekranı kapatmayan kısa geri bildirim; `toastDuration` sonra kendiliğinden kaybolur.
    @Published private(set) var toast: Toast?
    private var toastID = UUID()

    func show(error: String, settings: URL? = nil) {
        self.error = error
        errorSettings = settings
    }

    func dismissError() {
        error = nil
        errorSettings = nil
    }

    /// Yeni toast eskisinin yerine geçer; yalnız en son gösterilen süresi dolunca kalkar.
    /// `info` tamamlanan bir işlemi değil bir bilgiyi bildirir.
    func showToast(_ text: String, info: Bool = false) {
        let id = UUID()
        toastID = id
        toast = Toast(text: text, isInfo: info)
        Task { [weak self] in
            try? await Task.sleep(for: Self.toastDuration)
            if self?.toastID == id { self?.toast = nil }
        }
    }
}
