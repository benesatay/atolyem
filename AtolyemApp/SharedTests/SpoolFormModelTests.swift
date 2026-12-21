import XCTest
import AtolyemKit
@testable import Atolyem

@MainActor final class SpoolFormModelTests: XCTestCase {
    private let first = Filament(id: "a", brand: "Porima", material: "Silk PLA", color: "White", hex: "FFFFFF", profile: "GF1", created: "")
    func testExistingProductAndColorPrefillNewSpoolWithoutCopyingIdentityOrStatus() {
        var draft = FilamentDraft(filament: first); draft.id = ""; draft.label = ""
        let model = SpoolFormModel(draft: draft, products: FilamentProductGroup.group([first]))
        XCTAssertFalse(model.productID.isEmpty)
        XCTAssertFalse(model.colorID.isEmpty)
        XCTAssertTrue(model.canSave)
        model.selectColor("")
        XCTAssertEqual(model.draft.color, "")
        XCTAssertEqual(model.draft.hex, "")
        model.draft.color = "Rainbow"; model.draft.colorStyle = .multicolor
        XCTAssertEqual(model.draft.profile, "GF1")
        XCTAssertEqual(model.draft.id, "")
    }
    /// docs/memory-bank/filament-settings.md (FS-03).
    func testProductSelectionCopiesMakerLimits() throws {
        let limits = FilamentLimits(nozzleMin: 230, nozzleMax: 260, bedMin: 0, bedMax: 60)
        let silk = Filament(id: "b", brand: "Porima", material: "Silk PLA", color: "Gold", hex: "", profile: "GF1", created: "", limits: limits)
        let groups = FilamentProductGroup.group([first, silk])
        let model = SpoolFormModel(draft: FilamentDraft(), products: groups)
        model.selectProduct(groups[0].id)
        XCTAssertEqual(model.draft.limits, limits)
        model.draft.limits.bedMax = nil
        XCTAssertFalse(model.canSave, "aralığın tek ucu girilemez")
        model.selectProduct("")
        XCTAssertEqual(model.draft.limits, FilamentLimits())
        // Kaydedilmiş taslak aralığı taşır; aralıksız eski taslak da okunur.
        var draft = FilamentDraft(filament: silk); draft.id = ""
        XCTAssertEqual(try JSONDecoder().decode(FilamentDraft.self, from: JSONEncoder().encode(draft)).limits, limits)
        let old = try JSONDecoder().decode(FilamentDraft.self, from: Data(#"{"id":"","brand":"Porima","material":"PLA","color":"","hex":"","profile":"","status":"available","label":"","colorStyle":"solid"}"#.utf8))
        XCTAssertEqual(old.limits, FilamentLimits())
    }
    func testChoosingAnotherProductDoesNotCarryPreviousColorOrProfile() {
        let other = Filament(id: "b", brand: "eSUN", material: "PETG", color: "Black", hex: "000000", profile: "GF2", created: "")
        let groups = FilamentProductGroup.group([first, other])
        let model = SpoolFormModel(draft: FilamentDraft(filament: first), products: groups)
        model.selectProduct(groups.first { $0.brand == "eSUN" }!.id)
        XCTAssertEqual(model.draft.brand, "eSUN")
        XCTAssertEqual(model.draft.profile, "GF2")
        XCTAssertEqual(model.draft.color, "")
        XCTAssertEqual(model.draft.id, "a")
    }
    func testMixedProfileProductKeepsProfileOnlyWhenTheProductUsesIt() {
        let second = Filament(id: "c", brand: "Porima", material: "Silk PLA", color: "Gold", hex: "FFD700", profile: "GF3", created: "")
        let other = Filament(id: "d", brand: "eSUN", material: "PETG", color: "Black", hex: "000000", profile: "GF2", created: "")
        let groups = FilamentProductGroup.group([first, second, other])
        let mixed = groups.first { $0.brand == "Porima" }!
        XCTAssertTrue(mixed.hasMixedProfiles)
        let model = SpoolFormModel(draft: FilamentDraft(filament: second), products: groups)
        model.selectProduct(mixed.id)
        XCTAssertEqual(model.draft.profile, "GF3")
        model.selectProduct(groups.first { $0.brand == "eSUN" }!.id)
        model.selectProduct(mixed.id)
        XCTAssertEqual(model.draft.profile, "")
    }
    /// Kit docs/memory-bank/filament-inventory.md (FI-07).
    func testNewSpoolStartsFullAndWeighedRemainingClearsApproximate() {
        let model = SpoolFormModel(draft: FilamentDraft())
        XCTAssertEqual(model.draft.remaining, Filament.netGrams)
        var draft = FilamentDraft(filament: Filament(id: "a", brand: "Porima", material: "PLA", color: "", hex: "", profile: "", created: "", remaining: 120, remainingApprox: true))
        XCTAssertTrue(draft.remainingApprox)
        let edit = SpoolFormModel(draft: draft)
        edit.setRemaining(340)
        XCTAssertEqual(edit.draft.remaining, 340)
        XCTAssertFalse(edit.draft.remainingApprox)
        draft.remaining = -1
        XCTAssertFalse(SpoolFormModel(draft: draft).canSave)
    }
    func testInvalidLabelsCannotBeSaved() {
        var draft = FilamentDraft(filament: first); draft.label = "iki\nsatır"
        XCTAssertFalse(SpoolFormModel(draft: draft).canSave)
    }
}
