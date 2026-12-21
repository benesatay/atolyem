import Foundation
import AtolyemKit

/// MakerWorld dosyayı uygulamaya indirtmez (Cloudflare `cf-mitigated: challenge`); kullanıcı modeli tarayıcıda giriş
/// yapmış hâlde indirir. Bağlantıdaki model numarasını açıklamasında taşıyan en yeni 3MF İndirilenler'den alınır.
struct DownloadedModelFinder: Sendable {
    static let downloads = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
    let directory: URL

    init(directory: URL = Self.downloads) { self.directory = directory }

    /// En yeni dosyadan başlar, ilk eşleşmede durur; dilimlenmiş (`.gcode.3mf`) dosyalar proje değildir.
    func find(modelID: String) -> URL? {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .isRegularFileKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])) ?? []
        let projects = files.filter { $0.pathExtension.lowercased() == "3mf" && !$0.lastPathComponent.lowercased().hasSuffix(".gcode.3mf") }
            .compactMap { url -> (URL, Date)? in
                guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true else { return nil }
                return (url, values.contentModificationDate ?? .distantPast)
            }
            .sorted { $0.1 > $1.1 }
        return projects.first { file, _ in
            (try? ThreeMF.validate(file.path)) != nil && (try? ThreeMF.printInfo(file.path))?.makerWorldModelIDs.contains(modelID) == true
        }?.0
    }
}
