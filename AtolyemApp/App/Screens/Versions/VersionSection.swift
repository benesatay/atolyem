import Foundation

/// İşin başlığı ve tabla sırasıyla sürüm satırları; `header` boşsa hiçbir işe bağlanmayan sürümlerdir.
struct VersionSection: Identifiable {
    let id: String
    let header: BuildRowViewModel?
    let rows: [VersionRowViewModel]
}
