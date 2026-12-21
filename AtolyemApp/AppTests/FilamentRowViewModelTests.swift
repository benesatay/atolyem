import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class FilamentRowViewModelTests: XCTestCase {
    private let catalog = FilamentCatalog(directory: FileManager.default.temporaryDirectory)

    func testShowsColorAndProfileOrPlaceholder() {
        let plain = FilamentRowViewModel(filament: Fixture.filament(id: "a"), catalog: catalog)
        XCTAssertEqual(plain.title, "Makara · a")
        XCTAssertEqual(plain.detail, "Renk girilmedi · Kullanılabilir")
        XCTAssertFalse(plain.hasColor)
        let colored = FilamentRowViewModel(filament: Fixture.filament(id: "b", color: "Gümüş", hex: "C0C0C0", profile: "GFL96"), catalog: catalog)
        XCTAssertEqual(colored.detail, "Gümüş · GFL96 · Kullanılabilir")
        XCTAssertTrue(colored.hasColor)
    }

    func testEditAndDeleteCallTheirClosures() {
        let filament = Fixture.filament(id: "a")
        let row = FilamentRowViewModel(filament: filament, catalog: catalog)
        var routes: [AppRoute] = [], deleted: [Filament] = []
        row.onNavigate = { routes.append($0) }
        row.onDelete = { deleted.append($0) }
        row.edit()
        row.delete()
        XCTAssertEqual(routes, [.sheet(.filament(filament))])
        XCTAssertEqual(deleted, [filament])
    }
}
