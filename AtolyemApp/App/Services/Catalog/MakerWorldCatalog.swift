import Foundation
import AtolyemKit

/// Koleksiyonlar çoğu gizli ve tarayıcı dışı istemciye Cloudflare `403` döndüğü için kullanıcının tarayıcısında yer imiyle dışa
/// aktarılır ve İndirilenler'den alınır; model ayrıntısı herkese açık model bilgisinden okunur.
struct MakerWorldCatalog: Sendable {
    struct Export: Equatable, Sendable {
        let exported: Date
        let handle: String
        let collections: [CatalogCollection]
    }

    static let downloads = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
    static let fileName = "atolyem-koleksiyonlar"
    static let kind = "atolyem-makerworld-collections"
    /// Koleksiyonlar sayfasında çalışır; her koleksiyonu sayfa sayfa okuyup `atolyem-koleksiyonlar.json` olarak indirir.
    static let bookmarklet = "javascript:" + #"""
(async()=>{const p=JSON.parse(document.getElementById('__NEXT_DATA__')?.textContent||'{}').props?.pageProps||{};const list=p.favoritesList||[];if(!list.length){alert('Atölyem: MakerWorld profilindeki Koleksiyonlar sayfasında, giriş yapmışken bas.');return}const out=[];for(const c of list){const designs=[];for(let o=0;o<5000;o+=20){const r=await fetch('/api/v1/design-service/favorites/'+c.id+'/designs?offset='+o+'&limit=20');if(!r.ok){alert('Atölyem: '+c.title+' okunamadı ('+r.status+').');return}const j=await r.json();designs.push(...(j.hits||[]).map(h=>({id:String(h.id),title:h.title||'',creator:h.designCreator?.name||''})));if(!(j.hits||[]).length||designs.length>=j.total)break}out.push({name:c.title||String(c.id),designs})}const data={kind:'atolyem-makerworld-collections',handle:p.userInfo?.handle||'',exported:new Date().toISOString(),collections:out};const a=document.createElement('a');a.href=URL.createObjectURL(new Blob([JSON.stringify(data)],{type:'application/json'}));a.download='atolyem-koleksiyonlar.json';a.click();alert('Atölyem: '+out.length+' koleksiyon İndirilenler\'e kaydedildi.')})()
"""#

    let directory: URL
    let loadDetail: @Sendable (String) async -> CatalogDetail?

    init(directory: URL = Self.downloads, loadDetail: @escaping @Sendable (String) async -> CatalogDetail? = { await Self.fetchDetail($0) }) {
        self.directory = directory; self.loadDetail = loadDetail
    }

    /// İndirilenler'deki en yeni dışa aktarım; `after`'dan eskisi yok sayılır. Tarayıcı aynı adı `(1)` ekiyle yazar.
    func latestExport(after: Date?) -> Export? {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        return files.filter { $0.lastPathComponent.hasPrefix(Self.fileName) && $0.pathExtension.lowercased() == "json" }
            .compactMap { (try? Data(contentsOf: $0)).flatMap(Self.export) }
            .filter { export in after.map { export.exported > $0 } ?? true }
            .max { $0.exported < $1.exported }
    }

    static func export(_ data: Data) -> Export? {
        struct Design: Decodable { let id: String; let title: String; let creator: String }
        struct Collection: Decodable { let name: String; let designs: [Design] }
        struct File: Decodable { let kind: String; let handle: String; let exported: String; let collections: [Collection] }
        let dates = ISO8601DateFormatter()
        dates.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard data.count <= 20_000_000, let file = try? JSONDecoder().decode(File.self, from: data), file.kind == kind,
              let exported = dates.date(from: file.exported) else { return nil }
        let collections = file.collections.map { collection in
            CatalogCollection(name: collection.name, designs: collection.designs.filter { ExternalLinks.makerWorldDesign($0.id) != nil }
                .map { CatalogDesign(id: $0.id, name: $0.title, creator: $0.creator) })
        }
        return Export(exported: exported, handle: file.handle, collections: collections)
    }

    /// Yeni modellerin ayrıntısı; aynı anda en çok dört istek. Okunamayan model ayrıntısız kalır.
    func details(for ids: [String]) async -> [String: CatalogDetail] {
        await withTaskGroup(of: (String, CatalogDetail?).self) { group in
            var result: [String: CatalogDetail] = [:], queue = ids[...]
            for _ in 0..<4 { if let id = queue.popFirst() { group.addTask { (id, await loadDetail(id)) } } }
            while let (id, detail) = await group.next() {
                if let detail { result[id] = detail }
                if let next = queue.popFirst() { group.addTask { (next, await loadDetail(next)) } }
            }
            return result
        }
    }

    static func fetchDetail(_ id: String) async -> CatalogDetail? {
        guard let api = ExternalLinks.makerWorldDesign(id), let (data, response) = try? await URLSession.shared.data(from: api),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return detail(data)
    }

    /// Profil etiketi profil adı ve yayıncının süre tahminidir; A1 dilimlemesi değildir.
    static func detail(_ data: Data) -> CatalogDetail? {
        struct Instance: Decodable { let title: String?; let prediction: Double? }
        struct Design: Decodable { let summary: String?; let tags: [String]?; let instances: [Instance]? }
        guard let design = try? JSONDecoder().decode(Design.self, from: data) else { return nil }
        let instances = design.instances ?? []
        let profiles = instances.map { instance in
            [instance.title ?? "", instance.prediction.flatMap { $0 > 0 ? duration($0) : nil } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        }.filter { !$0.isEmpty }
        let minutes = instances.compactMap(\.prediction).filter { $0 > 0 }.min().map { $0 / 60 }
        return CatalogDetail(profiles: Array(profiles.prefix(64)), minutes: minutes, description: plainText(design.summary ?? ""), tags: design.tags ?? [])
    }

    private static func duration(_ seconds: Double) -> String {
        Duration.seconds(Int(min(seconds, 360_000))).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated).locale(Locale(identifier: "tr_TR")))
    }

    /// Açıklama HTML'dir; etiketler satır sonuna çevrilir, metin 4000 karakterle sınırlanır.
    static func plainText(_ html: String) -> String {
        var text = html.replacingOccurrences(of: "<(br|/p|/h[1-6]|/li|/div)[^>]*>", with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (entity, value) in [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&amp;", "&")] {
            text = text.replacingOccurrences(of: entity, with: value)
        }
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return String(lines.joined(separator: "\n").prefix(4000))
    }
}
