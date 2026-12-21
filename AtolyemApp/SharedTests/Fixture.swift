import Foundation
@testable import AtolyemKit

/// Uygulama testlerinin elle kurduğu arşiv satırları; backend yanıt fixture'ı `AtolyemKitTests`'tedir.
enum Fixture {
    static func job(state: String, verdict: String? = nil, versionID: String? = nil, checkPending: Bool = false) -> PrintJob {
        PrintJob(id: UUID().uuidString, version_id: versionID, state: state, started: "", verdict: verdict, link_evidence: "unmatched",
                 filamentCheckPending: checkPending)
    }

    /// Test paketine kopyalanan `TestFixtures` dosyası; kaynak klasörü Masaüstü'ndeyse host uygulama macOS izni isterdi.
    static func file(_ name: String) -> String {
        guard let path = Bundle(for: BundleToken.self).path(forResource: name, ofType: nil) else { fatalError("TestFixtures/\(name) test paketinde yok") }
        return path
    }

    static func monitor(_ state: String?, error: Double? = nil, stale: Bool = false) -> MonitorState {
        var report = PrinterReport()
        report.gcode_state = state
        report.print_error = error
        return MonitorState(status: .connected, lastMessage: Date(), stale: stale, data: report, error: "")
    }

    static func version(id: String, final: Int, project: String = "demo", source: String = "", note: String = "", created: String = "") -> ArchiveVersion {
        ArchiveVersion(id: id, project: project, variant: "standart", number: 1, source: source, note: note, created: created, final: final == 1)
    }

    static func model(id: String, collections: [String] = [], minutes: Double? = 90, scanned: String = "") -> CatalogModel {
        CatalogModel(id: id, name: "Model " + id, creator: "Tasarımcı", url: "https://makerworld.com/en/models/" + id, collections: collections, minutes: minutes,
                     scanned: scanned)
    }

    static func filament(id: String, brand: String = "Porima", material: String = "PLA", color: String = "", hex: String = "", profile: String = "") -> Filament {
        Filament(id: id, brand: brand, material: material, color: color, hex: hex, profile: profile, created: "")
    }
}

private final class BundleToken {}
