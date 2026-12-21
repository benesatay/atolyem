import Foundation
import ImageIO
import AtolyemKit

/// `preview_plates` ve `preview_toolpath`: gönderilecek plakaların görüntüsü. Arşive yalnız `AppModel.archive` ile gider; yanıtta dosya yolu yoktur.
@MainActor struct AgentPreviews {
    let app: AppModel

    /// Görüntüler soket mesaj sınırının altında kalacak kadar eklenir; sığmayanın yeri `image: nil`'dır.
    func plates(_ arguments: [String: Any]) async throws -> AgentReply {
        guard let id = arguments["version"] as? String, app.versions.contains(where: { $0.id == id }) else { throw ArchiveError("Sürüm bulunamadı.") }
        let previews = try await app.archive { try ThreeMF.platePreviews($0.verifiedFile(id, sliced: true)) }
        var images: [AgentReply.Image] = [], budget = Self.imageBudget
        let plates = previews.map { plate -> AgentResult.PlatePreview in
            var index: Int?
            if let data = plate.image, case let encoded = data.base64EncodedString(), encoded.utf8.count <= budget {
                budget -= encoded.utf8.count
                index = images.count
                images.append(AgentReply.Image(data: encoded, mimeType: "image/png"))
            }
            return AgentResult.PlatePreview(number: plate.number, name: plate.name, minutes: plate.seconds.map { $0 / 60 }, grams: plate.grams,
                                            filaments: plate.filaments.map { AgentResult.PlateFilament(slot: $0.slot, type: $0.type, color: $0.color, grams: $0.grams) },
                                            image: index)
        }
        var reply = try AgentReply.json(plates)
        reply.images = images
        return reply
    }

    static let imageBudget = AgentSocket.maxMessage * 3 / 4

    /// Katman önizlemesinin çizicisiyle ekran dışında tek kare; G-code arşiv kilidi dışında okunur.
    func toolpath(_ arguments: [String: Any]) async throws -> AgentReply {
        guard let id = arguments["version"] as? String, app.versions.contains(where: { $0.id == id }) else { throw ArchiveError("Sürüm bulunamadı.") }
        guard let plate = arguments["plate"] as? Int else { throw ArchiveError("Plaka numarası (`plate`) gerekir.") }
        let path = try await app.archive { try $0.verifiedFile(id, sliced: true) }
        let toolpath = try await Task.detached(priority: .userInitiated) { try ThreeMF.toolpath(path, plate: plate) }.value
        guard !toolpath.layers.isEmpty else { throw ArchiveError("Plaka \(plate) yolunda katman yok.") }
        let layer = min(max((arguments["layer"] as? Int) ?? toolpath.layers.count, 1), toolpath.layers.count)
        let scene = await Task.detached { ToolpathScene(id: 0, plate: plate, toolpath: toolpath) }.value
        guard let renderer = ToolpathRenderer() else { throw ArchiveError("Önizleme çizilemedi: Metal kullanılamıyor.") }
        renderer.show(scene)
        renderer.topLayer = layer - 1
        renderer.fitsDrawnLayers = true
        guard let image = renderer.image(width: 1200, height: 800), let jpeg = Self.jpeg(image) else { throw ArchiveError("Önizleme görüntüsü oluşturulamadı.") }
        var reply = try AgentReply.json(AgentResult.ToolpathPreview(plate: plate, layer: layer, layers: toolpath.layers.count, height: toolpath.layers[layer - 1].z,
                                                            segments: toolpath.segmentCount,
                                                            features: Toolpath.Feature.allCases.filter(toolpath.features.contains).map(ToolpathPalette.name)))
        reply.images = [AgentReply.Image(data: jpeg.base64EncodedString(), mimeType: "image/jpeg")]
        return reply
    }

    private static func jpeg(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
