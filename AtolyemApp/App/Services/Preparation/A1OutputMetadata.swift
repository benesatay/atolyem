import Foundation
import AtolyemKit

struct A1OutputMetadata {
    // İş kuralı: docs/memory-bank/print-delivery.md (PD-02).
    static func normalize(_ file: URL, machine: URL, runner: StudioProcessRun) throws {
        _ = try ThreeMF.validate(file.path, sliced: true)
        let models = try ThreeMF.printerModels(file.path)
        guard models.values.allSatisfy({ $0.isEmpty || $0 == "N2S" }) else {
            throw ArchiveError("Dilimleyici farklı yazıcı modeline ait çıktı üretti.")
        }
        guard models.values.contains("") else { return }
        let settings = try JSONSerialization.jsonObject(with: Data(contentsOf: machine)) as? [String: Any]
        guard settings?["printer_model"] as? String == "Bambu Lab A1",
              settings?["nozzle_diameter"] as? [String] == ["0.4"] else {
            throw ArchiveError("Eksik model kimliği için A1 0.4 mm profili doğrulanamadı.")
        }
        // Studio'nun XML'i yeniden yazılmaz; yalnız boş kimlik değeri değişir, biçim ve diğer alanlar bayt bayt kalır.
        let blank = #"key="printer_model_id" value="""#
        let xml = String(decoding: try ThreeMF.sliceMetadata(file.path), as: UTF8.self)
        guard xml.components(separatedBy: blank).count - 1 == models.values.filter(\.isEmpty).count else {
            throw ArchiveError("Dilimleyici XML çıktısındaki model kimliği alanı beklenen biçimde değil.")
        }
        let normalized = xml.replacingOccurrences(of: blank, with: #"key="printer_model_id" value="N2S""#)
        try replace("Metadata/slice_info.config", with: Data(normalized.utf8), in: file, runner: runner)
        try ThreeMF.validateA1Printer(file.path)
    }

    /// Studio CLI işlem profilini sistem profili sayar; listelenmeyen değişiklik Studio'da açılınca profil değerine döner.
    static func markDifferences(_ file: URL, system: [String: Any], filaments: [Int: Set<String>], runner: StudioProcessRun) throws {
        let entry = "Metadata/project_settings.config"
        let marked = try StudioDifferences.marked(Preparation.projectSettings(source: file.path), system: system, filaments: filaments)
        try replace(entry, with: JSONSerialization.data(withJSONObject: marked, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]), in: file, runner: runner)
    }

    private static func replace(_ entry: String, with data: Data, in file: URL, runner: StudioProcessRun) throws {
        let directory = file.deletingLastPathComponent().appendingPathComponent("metadata-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let target = directory.appendingPathComponent(entry)
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try data.write(to: target)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.arguments = ["-q", file.path, entry]
        process.currentDirectoryURL = directory
        try runner.run(process, timeout: 30)
        _ = try ThreeMF.validate(file.path, sliced: true)
    }
}
