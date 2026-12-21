import Foundation
import AtolyemKit

/// Model kapak görsellerinin adresleri. MakerWorld'ün model bilgisinden okunur, uygulama önbelleğinde saklanır;
/// görselin kendisi `URLCache` ile önbelleğe girer.
actor CoverLoader {
    static let shared = CoverLoader()

    private var covers: [String: String]
    private var inFlight: [String: Task<URL?, Never>] = [:]
    private let file: URL

    init() {
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("local.atolyem.covers")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        file = folder.appendingPathComponent("covers.json")
        covers = (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: file))) ?? [:]
    }

    /// Görseli olmayan ya da okunamayan modelde `nil`; aynı oturumda tekrar sorulmaz.
    func cover(for id: String) async -> URL? {
        if let known = covers[id] { return ExternalLinks.makerWorldCover(known) }
        if let task = inFlight[id] { return await task.value }
        let task = Task { await Self.fetch(id) }
        inFlight[id] = task
        let url = await task.value
        inFlight[id] = nil
        covers[id] = url?.absoluteString ?? ""
        if url != nil { try? JSONEncoder().encode(covers.filter { !$0.value.isEmpty }).write(to: file, options: .atomic) }
        return url
    }

    private static func fetch(_ id: String) async -> URL? {
        guard let api = ExternalLinks.makerWorldDesign(id),
              let (data, response) = try? await URLSession.shared.data(from: api),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cover = object["coverUrl"] as? String else { return nil }
        return ExternalLinks.makerWorldCover(cover)
    }
}
