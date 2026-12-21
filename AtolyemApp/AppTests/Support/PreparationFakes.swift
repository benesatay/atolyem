import Foundation
@testable import Atolyem
import AtolyemKit

/// Studio yerine fixture kopyalayan dilimleyici; verilen işlem profilini ve plakayı kaydeder.
struct MockPreparationSlicer: PreparationSlicer {
    var fixture = "prepared.gcode.3mf"
    var onSlice: (@Sendable () async -> Void)? = nil
    let processes = SlicedValues<URL?>()
    let plates = SlicedValues<Int?>()
    let sources = SlicedValues<URL>()
    let profiles = SlicedValues<[URL]>()
    func slice(source: URL, profiles: [URL], process: URL?, plate: Int?, outputDirectory: URL) async throws -> URL {
        await sources.append(source)
        await self.profiles.append(profiles)
        await processes.append(process)
        await plates.append(plate)
        if let onSlice { await onSlice() }
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let output = outputDirectory.appendingPathComponent("mock.gcode.3mf")
        try FileManager.default.copyItem(atPath: Fixture.file(fixture), toPath: output.path)
        try ProjectSettings.add(ProjectSettings.studio(profiles, process: process), to: output.path)
        return output
    }
}

/// Studio'nun dilimlenmiş 3MF'e yazdığı `Metadata/project_settings.config`.
enum ProjectSettings {
    /// Studio gibi işlem profilinin değerlerini, her yuvaya verilen filament profilinin adını, kimliğini, türünü ve nozul sıcaklığını
    /// ve yalnız Studio'nun kendi değiştirdiğini taşıyan değişen ayar listesini yazar.
    static func studio(_ profiles: [URL], process: URL? = nil) -> [String: Any] {
        let read = { (url: URL) in (try? JSONSerialization.jsonObject(with: Data(contentsOf: url))) as? [String: Any] ?? [:] }
        let json = profiles.map(read)
        func first(_ key: String) -> [String] { json.map { ($0[key] as? [String])?.first ?? "" } }
        return (process.map(read) ?? [:]).merging(["filament_settings_id": json.map { $0["name"] as? String ?? "" }, "filament_ids": json.map { $0["filament_id"] as? String ?? "" },
                "filament_type": first("filament_type"), "nozzle_temperature": first("nozzle_temperature"),
                "nozzle_temperature_initial_layer": first("nozzle_temperature"),
                "different_settings_to_system": ["enable_prime_tower"] + Array(repeating: "", count: profiles.count + 1)]) { _, filament in filament }
    }

    static func add(_ settings: [String: Any], to path: String) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("Metadata"), withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: settings).write(to: directory.appendingPathComponent("Metadata/project_settings.config"))
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zip.arguments = ["-q", path, "Metadata/project_settings.config"]
        zip.currentDirectoryURL = directory
        try zip.run(); zip.waitUntilExit()
        guard zip.terminationStatus == 0 else { throw ArchiveError("zip başarısız") }
    }
}

actor SlicedValues<Value: Sendable> {
    private(set) var values: [Value] = []
    func append(_ value: Value) { values.append(value) }
}

enum PreparationProfiles {
    /// Studio profil klasörünün yerine geçen filament, A1 makine ve işlem profilleri.
    static func write(_ root: URL, _ filaments: [(String, String)]) throws {
        for (name, material) in filaments {
            let json: [String: Any] = ["name": name, "filament_type": [material], "compatible_printers": ["Bambu Lab A1 0.4 nozzle"], "nozzle_temperature": ["230"]]
            try JSONSerialization.data(withJSONObject: json).write(to: root.appendingPathComponent(name + ".json"))
        }
        try JSONSerialization.data(withJSONObject: ["name":"Bambu Lab A1 0.4 nozzle", "printer_model":"Bambu Lab A1"]).write(to: root.appendingPathComponent("A1.json"))
        let process: [String: Any] = ["name": FilamentProfileResolver.defaultProcess, "from": "system", "compatible_printers": ["Bambu Lab A1 0.4 nozzle"],
                                      "wall_loops": "2", "sparse_infill_density": "15%", "enable_support": "0"]
        try JSONSerialization.data(withJSONObject: process).write(to: root.appendingPathComponent("process.json"))
    }

    /// `filament_id`'si ve nozul sıcaklığı verilen A1 filament profili.
    static func writeFilament(_ root: URL, name: String, material: String, id: String, nozzle: Int = 230) throws {
        let json: [String: Any] = ["name": name, "filament_type": [material], "filament_id": id, "compatible_printers": ["Bambu Lab A1 0.4 nozzle"],
                                   "nozzle_temperature": [String(nozzle)]]
        try JSONSerialization.data(withJSONObject: json).write(to: root.appendingPathComponent(name + ".json"))
    }
}
