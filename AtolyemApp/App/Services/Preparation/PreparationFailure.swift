import Foundation

/// Hazırlığın kullanıcının bir adım atmasını bekleyen durumları.
enum PreparationFailure: Error, Equatable {
    /// İndirilenler'de bağlantıdaki modelin 3MF'i yok.
    case notDownloaded

    var message: String {
        switch self {
        case .notDownloaded: "İndirilenler'de bu modelin 3MF'i yok. Model sayfasında giriş yapıp profili indir, sonra yeniden ara."
        }
    }
}
