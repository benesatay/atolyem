import Foundation
import AtolyemKit

/// Kayıtlar arşivdeki tek düz dosyada, `RecordBackup` biçiminde.
// İş kuralı: docs/memory-bank/filament-products.md (FG-07).
@MainActor final class LocalRecordStore: RecordStore {
    let url: URL
    var previousURL: URL { url.deletingPathExtension().appendingPathExtension("previous.json") }
    private var loaded: Data?
    private var records: [String: [String: any StoredRecord]] = [:]
    private var loadError: Error?
    private var listeners: [UUID: @MainActor () -> Void] = [:]

    init(url: URL) {
        self.url = url
        load()
    }

    static func url(archive root: String) -> URL {
        URL(fileURLWithPath: root).appendingPathComponent(".atolyem/records.json")
    }

    /// Yeni arşivin boş kayıt dosyası; var olan dosyanın üstüne yazılmaz.
    static func createEmpty(url: URL) throws {
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try RecordBackup([:]).encoded().write(to: url, options: .withoutOverwriting)
    }

    /// Dosyanın tuttuğu koleksiyonlar; `RecordBackup`'ın alanlarıdır.
    static let collections: Set<String> = [Project.collection, ArchiveVersion.collection, PrintJob.collection, PrintBuild.collection,
                                           StoredFilament.collection, FilamentProduct.collection, CatalogFeedback.collection,
                                           CatalogRecommendation.collection, Cleanup.collection]

    func apply(_ changes: [RecordChange]) async throws {
        guard !changes.isEmpty else { return }
        if let loadError { throw loadError }
        if let unknown = changes.first(where: { !Self.collections.contains($0.collection) }) {
            throw AppFailure(message: "Kayıt dosyası \(unknown.collection) koleksiyonunu tutmuyor.")
        }
        var next = records
        for change in changes { next[change.collection, default: [:]][change.id] = change.record }
        try write(RecordBackup(next).encoded())
        records = next
        for deliver in listeners.values { deliver() }
    }

    func listen<Record: StoredRecord>(_ type: Record.Type, onChange: @escaping @MainActor (Result<[Record], Error>) -> Void) -> RecordListener {
        let id = UUID()
        let deliver: @MainActor () -> Void = { [weak self] in
            guard let self else { return }
            onChange(Result { try self.list(Record.self) })
        }
        listeners[id] = deliver
        deliver()
        return RecordListener { [weak self] in MainActor.assumeIsolated { _ = self?.listeners.removeValue(forKey: id) } }
    }

    private func list<Record: StoredRecord>(_ type: Record.Type) throws -> [Record] {
        if let loadError { throw loadError }
        return records[Record.collection, default: [:]].values.compactMap { $0 as? Record }.sorted { $0.id < $1.id }
    }

    // Eksik ya da okunamayan dosya boş liste sayılmaz; üstüne yazılırsa kayıtlar silinirdi.
    private func load() {
        do {
            let data = try Data(contentsOf: url)
            records = try JSONDecoder().decode(RecordBackup.self, from: data).records
            loaded = data
        } catch {
            loadError = AppFailure(message: "Kayıt dosyası okunamadı (\(url.lastPathComponent)): " + error.localizedDescription)
        }
    }

    private func write(_ data: Data) throws {
        let current = try? Data(contentsOf: url)
        guard current == loaded else {
            throw AppFailure(message: "Kayıt dosyası uygulama dışında değişti; uygulamayı yeniden açın.")
        }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let current, !isWrittenToday(previousURL) { try current.write(to: previousURL, options: .atomic) }
            try data.write(to: url, options: .atomic)
            loaded = data
        } catch {
            throw AppFailure(message: "Kayıt dosyası yazılamadı: " + error.localizedDescription)
        }
    }

    private func isWrittenToday(_ url: URL) -> Bool {
        guard let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { return false }
        return Calendar.current.isDateInToday(date)
    }
}

extension RecordBackup {
    /// Koleksiyon adına, sonra kimliğe göre kayıtlar.
    var records: [String: [String: any StoredRecord]] {
        func keyed(_ records: [some StoredRecord]) -> [String: any StoredRecord] {
            Dictionary(records.map { ($0.id, $0 as any StoredRecord) }, uniquingKeysWith: { $1 })
        }
        return [Project.collection: keyed(projects), ArchiveVersion.collection: keyed(versions), PrintJob.collection: keyed(jobs),
                PrintBuild.collection: keyed(builds), StoredFilament.collection: keyed(filaments),
                FilamentProduct.collection: keyed(filament_products), CatalogFeedback.collection: keyed(feedback),
                CatalogRecommendation.collection: keyed(recommendations), Cleanup.collection: keyed(cleanups)]
    }

    init(_ records: [String: [String: any StoredRecord]]) {
        func list<Record: StoredRecord>(_ type: Record.Type) -> [Record] {
            records[Record.collection, default: [:]].values.compactMap { $0 as? Record }
        }
        self.init(projects: list(Project.self), versions: list(ArchiveVersion.self), jobs: list(PrintJob.self), builds: list(PrintBuild.self),
                  filaments: list(StoredFilament.self), filament_products: list(FilamentProduct.self),
                  feedback: list(CatalogFeedback.self), recommendations: list(CatalogRecommendation.self), cleanups: list(Cleanup.self))
    }
}
