import Foundation
import AtolyemKit

/// Bambu Studio'nun sistem filament profillerinden `filament_id` → profil adı. Yazıcı harici makarayı yalnız
/// profil kimliğiyle bildirir; ad Studio'nun kurulu profillerinden okunur.
struct FilamentCatalog {
    static let studio = FilamentCatalog(
        directory: URL(fileURLWithPath: "/Applications/BambuStudio.app/Contents/Resources/profiles/BBL/filament"),
        userDirectory: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/BambuStudio/user"))

    private(set) var names: [String: String] = [:]
    private(set) var presets: [FilamentPreset] = []

    init(directory: URL, userDirectory: URL? = nil) {
        for file in Self.files(in: directory) where file.lastPathComponent.hasSuffix(" @base.json") {
            guard let profile = Self.json(file), let id = profile["filament_id"] as? String, let name = profile["name"] as? String else { continue }
            names[id] = name.replacingOccurrences(of: " @base", with: "")
        }
        guard let userDirectory else { return }
        let ids = Dictionary(names.map { ($0.value, $0.key) }, uniquingKeysWith: { first, _ in first })
        // Kullanıcı profili `<ad> @BBL A1` gibi yazıcı profilini miras alır; o da `<ad> @base`'i, kimlik oradadır.
        for account in Self.files(in: userDirectory) {
            for file in Self.files(in: account.appendingPathComponent("filament")) where file.pathExtension == "json" {
                guard let preset = Self.json(file), let name = preset["name"] as? String else { continue }
                let words = name.components(separatedBy: " @")[0].split(separator: " ", maxSplits: 1)
                guard words.count == 2 else { continue }
                let printerProfile = (preset["inherits"] as? String).flatMap { Self.json(directory.appendingPathComponent($0 + ".json")) }
                let base = (printerProfile?["inherits"] as? String)?.replacingOccurrences(of: " @base", with: "")
                presets.append(FilamentPreset(brand: String(words[0]), material: String(words[1]), profile: base.flatMap { ids[$0] } ?? ""))
            }
        }
        presets.sort { "\($0.brand) \($0.material)".localizedStandardCompare("\($1.brand) \($1.material)") == .orderedAscending }
    }

    var profiles: [(id: String, name: String)] {
        names.map { (id: $0.key, name: $0.value) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Profil adı; Studio'da bulunmayan (kullanıcı tanımlı) profilde yazıcının bildirdiği marka ve tür.
    func name(for spool: PrinterSpool) -> String? {
        if let id = spool.tray_info_idx, let name = names[id] { return name }
        return spool.reportedName
    }

    private static func files(in directory: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
    }

    private static func json(_ file: URL) -> [String: Any]? {
        (try? Data(contentsOf: file)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }
}
