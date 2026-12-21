import XCTest
@testable import Atolyem
@testable import AtolyemKit

final class FilamentCatalogTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("filaments-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(#"{"name":"Generic PLA Silk @base","filament_id":"GFL96"}"#.utf8).write(to: directory.appendingPathComponent("Generic PLA Silk @base.json"))
        try Data(#"{"name":"Generic PLA Silk @BBL A1","filament_id":"GFL96-A1"}"#.utf8).write(to: directory.appendingPathComponent("Generic PLA Silk @BBL A1.json"))
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func spool(_ idx: String?, type: String?, brand: String? = nil) -> PrinterSpool {
        var spool = PrinterSpool()
        spool.tray_info_idx = idx
        spool.tray_type = type
        spool.tray_sub_brands = brand
        return spool
    }

    func testNamesSpoolFromStudioBaseProfile() {
        let catalog = FilamentCatalog(directory: directory)
        XCTAssertEqual(catalog.names, ["GFL96": "Generic PLA Silk"])
        XCTAssertEqual(catalog.name(for: spool("GFL96", type: "PLA")), "Generic PLA Silk")
    }

    func testUnknownProfileFallsBackToReportedBrandAndType() {
        let catalog = FilamentCatalog(directory: directory)
        XCTAssertEqual(catalog.name(for: spool("P1234", type: "PLA", brand: "")), "PLA")
        XCTAssertEqual(catalog.name(for: spool(nil, type: "PETG", brand: "Porima")), "Porima PETG")
        XCTAssertNil(catalog.name(for: spool(nil, type: nil)))
    }
}
