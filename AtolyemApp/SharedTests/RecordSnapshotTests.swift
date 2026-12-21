import XCTest
@testable import AtolyemKit
@testable import Atolyem

final class RecordSnapshotTests: XCTestCase {
    private static let secrets = ["SERIAL-SECRET", "DEVICE-KEY-SECRET", "/arsiv/yol/model.3mf", "/arsiv/yol/sliced.gcode.3mf",
                                  "SHA-SECRET", "printer_file.gcode.3mf", "https://kaynak.example"]

    /// Kayıt dosyasına giden alanlar sabittir; erişim kodu, IP, seri, `device_key`, yazıcıdaki dosya adı ve dosya yolu hiçbir belgeye girmez.
    func testRecordsCarryOnlyTheAllowedFields() throws {
        var spool = PrinterSpool(); spool.tray_type = "PLA"; spool.tray_info_idx = "GFL99"; spool.tray_color = "000000FF"; spool.tray_sub_brands = ""
        let job = PrintJob(id: "j1", version_id: "v1", project: "p1", variant: "standart", number: 2, state: "FINISH", started: "2026-01-01T00:00:00Z",
                           ended: "2026-01-01T01:00:00Z", verdict: "final", note: "iyi", link_evidence: "sent_from_app",
                           filaments: [JobFilament(filament_id: "f1", plate: 1, color: "Mavi", result: "available")], filamentCheckPending: false, spool: spool,
                           events: [JobEvent(kind: "FINISH", created: "2026-01-01T01:00:00Z")], build_id: "b1", build_plate: 2, plate_parts: "0123456789abcdef")
        let build = PrintBuild(id: "b1", project: "p1", design: "US123", created: "2026-01-01T00:00:00Z",
                               plates: [BuildPlate(number: 2, name: "02_govde", parts: "0123456789abcdef")], planned: true, verdict: PrintBuild.liked)
        let version = ArchiveVersion(id: "v1", project: "p1", variant: "standart", number: 2, source: "https://makerworld.com/en/models/123",
                                     note: "not", created: "2026-01-01T00:00:00Z", final: true, design: "US123",
                                     recipe: PreparationRecipe(source: "", profileID: "", assignments: [MaterialAssignment(slot: 1, filamentID: "f1", profileName: "Porima PLA")], plate: 2))
        let project = Project(id: "p1", name: "Vazo", status: "accepted")
        var filament = StoredFilament(Fixture.filament(id: "f1", color: "Mavi", hex: "#0000FF", profile: "Generic PLA"))
        filament.remainingGrams = 800

        XCTAssertEqual(try keys(project), ["id", "name", "status"])
        XCTAssertEqual(try keys(version), ["id", "project", "variant", "number", "source", "note", "created", "final", "keep", "design", "recipe"])
        XCTAssertEqual(try keys(job), ["id", "version_id", "project", "variant", "number", "state", "started", "ended", "verdict", "note",
                                       "link_evidence", "filaments", "filamentCheckPending", "spool", "events", "build_id", "build_plate", "plate_parts"])
        XCTAssertEqual(try keys(build), ["id", "project", "design", "created", "plates", "planned", "verdict"])
        XCTAssertEqual(try keys(filament), ["id", "brand", "material", "color", "hex", "profile", "status", "label", "colorStyle", "remainingGrams", "remainingApprox"])
        var product = FilamentProduct(brand: " Porima ", material: "Smart  PLA", limits: FilamentLimits(nozzleMin: 210, nozzleMax: 240, bedMin: 0, bedMax: 60))
        product.drying = "2-4 sa / 30-40 °C"; product.maxVolumetricSpeed = 12; product.maxSpeed = 300; product.sources = ["https://porima3d.com"]; product.notes = "not"
        XCTAssertEqual(try keys(product), ["id", "brand", "material", "limits", "drying", "maxVolumetricSpeed", "maxSpeed", "sources", "notes"])
        XCTAssertEqual(product.id, "porima smart pla")
        let feedback = CatalogFeedback(id: "printed_j1", model_id: "1", event_time: "t", event_type: "printed", notes: "j1")
        let recommendation = CatalogRecommendation(id: "2026-10-27", short: "1", long: "2")
        XCTAssertEqual(try keys(feedback), ["id", "model_id", "event_time", "event_type", "notes"])
        XCTAssertEqual(try keys(recommendation), ["id", "short", "long"])
        let cleanup = Cleanup(id: "0123456789abcdef0123456789abcdef", created: "2026-01-01T00:00:00Z", projects: [project], versions: [version], jobs: [job])
        XCTAssertEqual(try keys(cleanup), ["id", "created", "projects", "versions", "jobs"])
        for record in [project, version, job, build, filament, feedback, recommendation, cleanup] as [any StoredRecord] {
            let text = String(decoding: try JSONEncoder().encode(record), as: UTF8.self)
            for secret in Self.secrets { XCTAssertFalse(text.contains(secret.replacingOccurrences(of: "/", with: "\\/")), secret) }
        }
    }

    /// Mac'in eşitlemesinin yazdığı özet belge, göç tam kaydı yazana kadar okunur.
    func testSummaryVersionDecodesWithoutSourceAndNote() throws {
        let data = Data(#"{"id":"v1","project":"p","variant":"v","number":1,"created":"date","final":true,"modelID":"123"}"#.utf8)
        let version = try JSONDecoder().decode(ArchiveVersion.self, from: data)
        XCTAssertEqual([version.source, version.note], ["", ""])
        XCTAssertTrue(version.isFinal)
        XCTAssertFalse(version.keep)
    }

    private func keys(_ record: some StoredRecord) throws -> Set<String> {
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? [String: Any]
        return Set((object ?? [:]).keys)
    }
}
