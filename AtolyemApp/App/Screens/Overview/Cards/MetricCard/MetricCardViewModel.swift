import Foundation

/// Genel bakıştaki sayı kartı; dokununca ilgili sekmeye gider.
@MainActor final class MetricCardViewModel: CardModel {
    let title: String
    let value: Int
    let icon: String
    let tab: AppTab

    init(title: String, value: Int, icon: String, tab: AppTab) {
        self.title = title
        self.value = value
        self.icon = icon
        self.tab = tab
        super.init(id: title)
    }

    var hint: String { "\(tab.title) ekranını açar" }

    func open() { onNavigate?(.tab(tab)) }
}
