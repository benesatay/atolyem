import Foundation
import AtolyemKit

/// Ajanın temizliğinin iki uygulamada aynı okunan metinleri (kit PB-10).
enum CleanupText {
    static let sectionTitle = "Ajanın son temizliği"

    /// Ne zaman ve kaç kayıt silindiği.
    static func title(_ cleanup: Cleanup) -> String {
        var counts: [String] = []
        if !cleanup.versions.isEmpty { counts.append("\(cleanup.versions.count) sürüm") }
        if !cleanup.projects.isEmpty { counts.append("\(cleanup.projects.count) proje") }
        return ArchiveDate.dateTime(cleanup.created) + " · " + counts.joined(separator: ", ")
    }

    /// Silinen kayıtların adları; sürümün projesi temizlikte ya da listede aranır.
    static func detail(_ cleanup: Cleanup, projects: [Project]) -> String {
        let known = cleanup.projects + projects
        func name(_ id: String) -> String { known.first { $0.id == id }?.name ?? id }
        let versions = cleanup.versions.map { name($0.project) + " · " + $0.label }
        return (versions + cleanup.projects.map(\.name)).joined(separator: ", ")
    }

    static let undone = "Temizlik geri alındı"
}
