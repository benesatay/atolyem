import Foundation
import AtolyemKit

@MainActor final class RecommendationsViewModel: ScreenModel {
    @Published private(set) var rows: [ModelCardViewModel] = []

    var loadTitle: String { rows.isEmpty ? "Aday getir" : "Yenile" }

    /// İlk satır ana aday, ikincisi alternatif. Günün seçimi ve `recommended` geri bildirimi kayıtlara yazılır.
    // İş kuralı: docs/memory-bank/filament-products.md (FG-05).
    func load() async {
        do { try app.data.ready() } catch { return show(error: AppFailure.describe(error)) }
        let selection = CatalogRules.recommend(models: app.models, feedback: app.data.modelFeedback, saved: app.data.recommendations)
        if let recommendation = selection.recommendation {
            do { try await app.data.write(modelFeedback: selection.feedback, recommendations: [recommendation]) } catch {
                return show(error: "Öneri kaydedilemedi: " + AppFailure.describe(error))
            }
        }
        if selection.picks.isEmpty { showToast("Koleksiyonda şu an önerilecek aday yok", info: true) }
        rows = selection.picks.map { bind(ModelCardViewModel(model: $0.model, badge: $0.slot == 0 ? "Ana aday" : nil)) }
    }
}
