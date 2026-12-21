import Foundation
import AtolyemKit

struct VersionBrowser {
    var query = ""
    var oldestFirst = false

    static func badge(_ version: ArchiveVersion) -> String {
        for part in version.variant.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            if part.first == "v", let number = Int(part.dropFirst()), number > 0 {
                return "V\(number)"
            }
        }
        return "V\(version.number)"
    }

    static func subtitle(_ version: ArchiveVersion) -> String {
        let tag = badge(version).lowercased()
        let words = version.variant.split(whereSeparator: { $0 == "_" || $0 == "-" || $0.isWhitespace })
        let detail = words.drop { $0.lowercased() != tag }.dropFirst()
        return (detail.isEmpty ? words[...] : detail)
            .filter { $0.lowercased() != tag }
            .map { ["petg", "pla", "abs", "tpu", "asa"].contains($0.lowercased()) ? $0.uppercased() : String($0) }
            .joined(separator: " ")
    }

    static func filament(_ version: ArchiveVersion, spools: [Filament]) -> String {
        (version.recipe?.assignments ?? []).map { assignment in
            guard let spool = spools.first(where: { $0.id == assignment.filamentID }) else { return assignment.profileName }
            return [spool.brand, spool.material, spool.color, spool.label, assignment.profileName]
                .filter { !$0.isEmpty }.joined(separator: " ")
        }.joined(separator: " · ")
    }

    func matches(_ version: ArchiveVersion, name: String, filament: String) -> Bool {
        let terms = normalized(query).split(separator: " ")
        guard !terms.isEmpty else { return true }
        let text = normalized([name, version.project, version.label, Self.badge(version), filament, version.note].joined(separator: " "))
        return terms.allSatisfy { text.contains($0) }
    }

    func precedes(_ lhs: ArchiveVersion, _ rhs: ArchiveVersion) -> Bool {
        let left = date(lhs.created)
        let right = date(rhs.created)
        if let left, let right, left != right { return oldestFirst ? left < right : left > right }
        if (left == nil) != (right == nil) { return left != nil }
        return lhs.id < rhs.id
    }

    private func date(_ text: String) -> Date? {
        (try? Date(text, strategy: .iso8601)) ?? (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
    }

    private func normalized(_ text: String) -> String {
        text.lowercased(with: Locale(identifier: "tr_TR"))
            .replacingOccurrences(of: "ı", with: "i")
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "tr_TR"))
            .replacingOccurrences(of: "_", with: " ")
    }
}
