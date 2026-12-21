import Foundation

/// Tek kaydın yazımı; `record` `nil` ise kayıt silinir.
struct RecordChange: Sendable {
    let collection: String
    let id: String
    let record: (any StoredRecord)?

    static func set(_ record: some StoredRecord) -> RecordChange {
        RecordChange(collection: type(of: record).collection, id: record.id, record: record)
    }

    static func delete<Record: StoredRecord>(_ type: Record.Type, id: String) -> RecordChange {
        RecordChange(collection: Record.collection, id: id, record: nil)
    }
}
