import AtolyemKit

/// Baskı kaydı kayıt dosyasının `jobs` koleksiyonundadır; alanları kit'teki `PrintJob`'unkilerdir.
extension PrintJob: StoredRecord {
    static let collection = "jobs"
}
