import Foundation

struct AppFailure: LocalizedError {
    let message: String
    /// Sorun bir sistem ayarıyla çözülüyorsa o ayarın adresi; hata penceresi onu açan düğme gösterir.
    var settings: URL? = nil
    var errorDescription: String? { message }

    /// Kullanıcıya gösterilecek metin; açıklaması olmayan hata genel bir girişle verilir.
    static func describe(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? "İşlem tamamlanamadı: " + error.localizedDescription
    }
}
