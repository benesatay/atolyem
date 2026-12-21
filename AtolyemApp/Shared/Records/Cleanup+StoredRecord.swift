import AtolyemKit

/// Ajanın temizliği kayıt dosyasının `cleanups` koleksiyonundadır; geri alınınca ya da süresi dolunca silinir.
extension Cleanup: StoredRecord {
    static let collection = "cleanups"
}
