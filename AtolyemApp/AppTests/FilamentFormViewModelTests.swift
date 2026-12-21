import XCTest
import SwiftUI
import AtolyemKit
@testable import Atolyem

@MainActor
final class FilamentFormViewModelTests: XCTestCase {
    private var directory: URL!
    private let editor = FakeFilamentEditor()

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("filaments-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(#"{"name":"Generic PLA Silk @base","filament_id":"GFL96"}"#.utf8).write(to: directory.appendingPathComponent("Generic PLA Silk @base.json"))
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    func testSaveNeedsBrandAndMaterialButNotColor() {
        let model = FilamentFormViewModel(app: TestApp().model, editor: editor, catalog: FilamentCatalog(directory: directory))
        model.brand = "Porima"
        XCTAssertFalse(model.canSave)
        model.material = "  "
        XCTAssertFalse(model.canSave)
        model.material = "PLA"
        XCTAssertTrue(model.canSave)
    }

    func testEditingStartsFromSavedFilamentWithoutRefilling() throws {
        let saved = try JSONDecoder().decode(Filament.self, from: Data(#"{"id":"a","brand":"Porima","material":"PETG","color":"","hex":"","profile":"GFL96","created":""}"#.utf8))
        let model = FilamentFormViewModel(app: TestApp().model, editor: editor, filament: saved, catalog: FilamentCatalog(directory: directory))
        XCTAssertTrue(model.isEditing)
        XCTAssertEqual([model.brand, model.material, model.colorName, model.hex, model.profile], ["Porima", "PETG", "", "", "GFL96"])
    }

    func testUserPresetsAreReadWithTheirSystemProfile() throws {
        try Data(#"{"name":"Generic PLA Silk @BBL A1","inherits":"Generic PLA Silk @base"}"#.utf8).write(to: directory.appendingPathComponent("Generic PLA Silk @BBL A1.json"))
        let user = directory.appendingPathComponent("user")
        let presets = user.appendingPathComponent("123/filament")
        try FileManager.default.createDirectory(at: presets.appendingPathComponent("base"), withIntermediateDirectories: true)
        try Data(#"{"name":"Porima Silk PLA @BBL A1","inherits":"Generic PLA Silk @BBL A1"}"#.utf8).write(to: presets.appendingPathComponent("Porima Silk PLA @BBL A1.json"))
        try Data(#"{"name":"eSUN PETG @BBL A1 v1","inherits":"Generic PETG @BBL A1"}"#.utf8).write(to: presets.appendingPathComponent("eSUN PETG @BBL A1 v1.json"))
        try Data(#"{"name":"Porima PLA","inherits":"Generic PLA @BBL A1"}"#.utf8).write(to: presets.appendingPathComponent("base/Porima PLA.json"))
        try Data(#"{"name":"Tek"}"#.utf8).write(to: presets.appendingPathComponent("Tek.json"))
        XCTAssertEqual(FilamentCatalog(directory: directory, userDirectory: user).presets, [
            .init(brand: "eSUN", material: "PETG", profile: ""),
            .init(brand: "Porima", material: "Silk PLA", profile: "GFL96"),
        ])
    }

    func testProfileFillsOnlyEmptyBrandAndMaterial() {
        let catalog = FilamentCatalog(directory: directory)
        let model = FilamentFormViewModel(app: TestApp().model, editor: editor, catalog: catalog)
        XCTAssertEqual(model.profiles.map(\.id), ["GFL96"])
        model.profile = "GFL96"
        XCTAssertEqual([model.brand, model.material], ["Generic", "PLA Silk"])
        let typed = FilamentFormViewModel(app: TestApp().model, editor: editor, catalog: catalog)
        typed.brand = "Porima"
        typed.profile = "GFL96"
        XCTAssertEqual([typed.brand, typed.material], ["Porima", ""])
    }

    func testSaveAddsNewAndUpdatesEditedFilament() async {
        let app = TestApp().model
        let model = FilamentFormViewModel(app: app, editor: editor, catalog: FilamentCatalog(directory: directory))
        model.brand = "Porima"
        model.material = "PLA"
        let saved = await model.save()
        XCTAssertTrue(saved)
        XCTAssertEqual(editor.saves, ["add Porima PLA "])
        let edit = FilamentFormViewModel(app: app, editor: editor, filament: Fixture.filament(id: "a"), catalog: FilamentCatalog(directory: directory))
        edit.material = "PETG"
        editor.result = false
        let updated = await edit.save()
        XCTAssertFalse(updated)
        XCTAssertEqual(editor.saves.last, "update a Porima PETG ")
        app.busy = true
        XCTAssertFalse(edit.canSave)
    }

    func testColorHexRoundTripsAndPrinterAlphaIsRead() throws {
        XCTAssertEqual(Color(filamentHex: "C0C0C0")?.filamentHex, "C0C0C0")
        XCTAssertEqual(NSColor(try XCTUnwrap(Color(filamentHex: "FF000080"))).alphaComponent, 128.0 / 255, accuracy: 0.001)
        XCTAssertNil(Color(filamentHex: "+FFFFF"))
        XCTAssertNil(Color(filamentHex: "silver"))
    }
}
