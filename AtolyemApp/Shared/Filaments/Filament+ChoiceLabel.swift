import AtolyemKit

extension Filament {
    /// Makara seçicilerindeki satır: ürün, renk ve makara adı.
    var choiceLabel: String {
        "\(brand) \(material) · \(color.isEmpty ? "Renk bilinmiyor" : color) · \(displayLabel)"
    }
}
