import SwiftUI

/// Ekranların ortak yüzeyi: pencere zemininden ayrışan, yuvarlak köşeli kart.
struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
    }
}

/// Satırları ince çizgiyle ayrılmış tek kart.
struct CardList<Data: RandomAccessCollection, Row: View>: View where Data.Element: Identifiable {
    let data: Data
    @ViewBuilder let row: (Data.Element) -> Row

    var body: some View {
        Card(padding: 0) {
            LazyVStack(spacing: 0) {
                ForEach(Array(data.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Divider().padding(.leading, 16) }
                    row(item)
                }
            }
        }
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

extension Color {
    /// Listede seçili satırın zemini; sistem vurgu rengini izler.
    static let selectedRow = Color.accentColor.opacity(0.14)
}

extension View {
    /// Pencerenin üstünde yüzen öğelerin (toast) gölgesi.
    func floatingShadow() -> some View {
        shadow(color: .black.opacity(0.12), radius: 12, y: 4)
    }
}
