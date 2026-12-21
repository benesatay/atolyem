import AtolyemKit

/// Proje kaydı kayıt dosyasının `projects` koleksiyonundadır; klasörü ve dosyaları Mac'te arşivdedir.
extension Project: StoredRecord {
    static let collection = "projects"
}
