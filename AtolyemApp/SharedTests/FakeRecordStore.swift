import Foundation
@testable import Atolyem

/// Bellekteki kayıt deposu: belgeler koleksiyon ve kimliğe göre tutulur, her `apply` çağrısı kaydedilir.
/// Koleksiyon dinleyicileri her yazımdan sonra güncel listeyi alır; açılan dinleyici `listens`'te sayılır.
@MainActor final class FakeRecordStore: RecordStore {
    private(set) var documents: [String: [String: any StoredRecord]] = [:]
    private(set) var batches: [[RecordChange]] = []
    var error: Error?
    private(set) var listens = 0
    var onApply: (() -> Void)?
    private var listeners: [UUID: @MainActor () -> Void] = [:]

    func apply(_ changes: [RecordChange]) async throws {
        if let error { throw error }
        batches.append(changes)
        for change in changes { documents[change.collection, default: [:]][change.id] = change.record }
        onApply?()
        notify()
    }

    func put(_ records: [any StoredRecord]) {
        for record in records { documents[type(of: record).collection, default: [:]][record.id] = record }
        notify()
    }

    func listen<Record: StoredRecord>(_ type: Record.Type, onChange: @escaping @MainActor (Result<[Record], Error>) -> Void) -> RecordListener {
        listens += 1
        let id = UUID()
        let deliver: @MainActor () -> Void = { [weak self] in
            guard let self else { return }
            if let error = self.error { return onChange(.failure(error)) }
            let records = self.documents[Record.collection, default: [:]].values.compactMap { $0 as? Record }
            onChange(.success(records.sorted { $0.id < $1.id }))
        }
        listeners[id] = deliver
        deliver()
        return RecordListener { [weak self] in MainActor.assumeIsolated { _ = self?.listeners.removeValue(forKey: id) } }
    }

    private func notify() {
        for deliver in listeners.values { deliver() }
    }
}
