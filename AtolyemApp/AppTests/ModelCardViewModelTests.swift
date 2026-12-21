import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class ModelCardViewModelTests: XCTestCase {
    func testPresentsModelAndLoadsCover() async {
        let cover = URL(string: "https://public-cdn.bblmw.com/kapak.png")!
        let card = ModelCardViewModel(model: Fixture.model(id: "42"), badge: "Ana aday", loadCover: { _ in cover })
        XCTAssertEqual(card.id, "42")
        XCTAssertEqual(card.name, "Model 42")
        XCTAssertTrue(card.detail.hasPrefix("Tasarımcı · "))
        XCTAssertEqual(card.badge, "Ana aday")
        XCTAssertNil(card.cover)
        await card.load()
        XCTAssertEqual(card.cover, cover)
    }

    func testSelectOpensModelDetail() {
        let model = Fixture.model(id: "42")
        let card = ModelCardViewModel(model: model, loadCover: { _ in nil })
        var routes: [AppRoute] = []
        card.onNavigate = { routes.append($0) }
        card.select()
        XCTAssertEqual(routes, [.sheet(.modelDetail(model))])
    }

    func testScreenBindsCardNavigationToCoordinator() {
        let coordinator = FakeCoordinator()
        let screen = LibraryViewModel(app: TestApp().model, coordinator: coordinator)
        let model = Fixture.model(id: "7")
        screen.bind(ModelCardViewModel(model: model, loadCover: { _ in nil })).select()
        XCTAssertEqual(coordinator.routes, [.sheet(.modelDetail(model))])
    }
}
