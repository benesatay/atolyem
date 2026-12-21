import Foundation

/// Kayıtların tutulduğu yer. Hata metni kullanıcıya gösterilecek biçimdedir; testler sahtesini verir.
protocol RecordStore: AnyObject {
    /// Yazımların hepsi ya uygulanır ya hiçbiri.
    func apply(_ changes: [RecordChange]) async throws
    /// Koleksiyonun bütün kayıtları: ilk yanıt mevcut liste, sonrası her yazımda gelir.
    @MainActor func listen<Record: StoredRecord>(_ type: Record.Type, onChange: @escaping @MainActor (Result<[Record], Error>) -> Void) -> RecordListener
}
