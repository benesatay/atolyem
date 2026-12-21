import Foundation

/// İndirilenler'de bulunan model dosyası ve aynı modeli taşıyan, seçilmeyen daha eski dosyaların adları.
struct DownloadedModel: Equatable, Sendable {
    let file: URL
    let others: [String]
}
