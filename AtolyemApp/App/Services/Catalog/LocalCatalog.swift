import Foundation
import AtolyemKit

/// Model kataloğu: uygulama klasöründe tek dosya. MakerWorld'den yeniden üretilebildiği için kayıt dosyasına ve arşive girmez.
// İş kuralı: docs/memory-bank/filament-products.md (FG-05).
@MainActor final class LocalCatalog: ObservableObject {
    struct Contents: Codable, Equatable {
        var models: [CatalogModel] = []
        /// Son içe aktarılan MakerWorld dışa aktarımının zamanı; ondan eski dosya yeniden alınmaz.
        var exported: Date?
        /// MakerWorld kullanıcı adı; Güncelle koleksiyonlar sayfasını bununla açar.
        var handle = ""
    }

    static let defaultFile = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Atolyem/catalog.json")

    @Published private(set) var contents: Contents
    let file: URL

    init(file: URL = LocalCatalog.defaultFile) {
        self.file = file
        contents = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Contents.self, from: $0) } ?? Contents()
    }

    var models: [CatalogModel] { contents.models }

    /// Dosya yazılamazsa bellekteki katalog da değişmez.
    func save(_ update: (inout Contents) -> Void) throws {
        var next = contents
        update(&next)
        next.models.sort { $0.id < $1.id }
        guard next != contents else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(next).write(to: file, options: .atomic)
        } catch {
            throw AppFailure(message: "Model kataloğu kaydedilemedi: " + error.localizedDescription)
        }
        contents = next
    }
}
