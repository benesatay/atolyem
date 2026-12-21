import Foundation
import AtolyemKit

struct PreparedSource: Sendable {
    let directory: URL
    let source: URL
    /// Kullanıcının indirdiği ya da seçtiği dosyanın adı.
    let fileName: String
    let slots: [MaterialSlot]
    /// Studio'daki plakalar; plaka bilgisi olmayan dosyada boş.
    let plates: [SourcePlate]
    /// Nesneler, plakaları ve Studio'da nesneye verilmiş ayarları; nesne ayarı hedefi.
    let objects: [SourceObject]
    let sha256: String
    let info: PrintInfo
    /// Kaynağın gömülü işlem ayarları; formun başlangıç değeri.
    let settings: SliceSettings
    /// Dosya İndirilenler'den bulunduysa aynı modeli taşıyan, seçilmeyen daha eski dosyaların adları.
    var otherDownloads: [String] = []
    /// Kaynakta katmana eklenmiş duraklatma ve renk değişimlerinin yükseklikleri (mm); dilimlenen dosyada görünmeyebilir.
    var layerStops: [Double] = []
}
