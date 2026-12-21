import XCTest
import AtolyemKit
@testable import Atolyem

// İş kuralı: kit docs/memory-bank/filament-inventory.md (FI-05).
final class SpoolCheckPlanTests: XCTestCase {
    private func spool(_ id: String, _ material: String, profile: String, hex: String = "", status: FilamentStatus = .available) -> Filament {
        Filament(id: id, brand: "Porima", material: material, color: "", hex: hex, profile: profile, created: "", status: status)
    }
    private func report(_ profile: String) -> PrinterSpool {
        var spool = PrinterSpool(); spool.tray_info_idx = profile; spool.tray_color = "FF0000FF"
        return spool
    }
    private lazy var inventory = [spool("pla", "PLA", profile: "GFL99"), spool("smart", "Smart PLA", profile: "GFL99"),
                                  spool("petg", "PETG", profile: "GFG99"), spool("done", "PETG", profile: "GFG99", status: .empty)]

    func testSingleReportedMatchIsChosenWithoutAsking() {
        let plan = SpoolCheckPlan(reported: report("GFG99"), assigned: [], inventory: inventory)
        XCTAssertEqual(plan.preselected?.id, "petg")
        XCTAssertFalse(plan.needsChoice)
        XCTAssertEqual(plan.drafts(choosing: "").map(\.id), ["petg"])
    }
    func testSeveralMatchesAskOnlyAmongThem() {
        let plan = SpoolCheckPlan(reported: report("GFL99"), assigned: [], inventory: inventory)
        XCTAssertTrue(plan.needsChoice)
        XCTAssertEqual(plan.candidates.map(\.id), ["pla", "smart"])
        XCTAssertTrue(plan.drafts(choosing: "").isEmpty)
        XCTAssertEqual(plan.drafts(choosing: "smart").map(\.id), ["smart"])
        XCTAssertTrue(plan.drafts(choosing: "petg").isEmpty)
    }
    func testUnknownSpoolAsksAmongAvailableAndAssignedSpoolsAreNotRechosen() {
        let unknown = SpoolCheckPlan(reported: nil, assigned: [], inventory: inventory)
        XCTAssertTrue(unknown.needsChoice)
        XCTAssertEqual(unknown.candidates.map(\.id), ["pla", "smart", "petg"])
        let assigned = SpoolCheckPlan(reported: report("GFL99"), assigned: [inventory[2]], inventory: inventory)
        XCTAssertFalse(assigned.needsChoice)
        XCTAssertEqual(assigned.drafts(choosing: "pla").map(\.id), ["petg"])
    }
}
