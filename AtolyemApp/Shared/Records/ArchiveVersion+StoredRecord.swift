import AtolyemKit

/// Sürüm kaydı kayıt dosyasının `versions` koleksiyonundadır; dosya yolları ve özetler Mac'te arşivde kalır.
extension ArchiveVersion: StoredRecord {
    static let collection = "versions"
}
