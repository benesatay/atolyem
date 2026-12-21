import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class ContentViewModelTests: XCTestCase {
    func testSubtitleOnlyOnLibraryAndTabsGoThroughCoordinator() {
        let test = TestApp(), app = test.model, coordinator = FakeCoordinator()
        let content = content(app, coordinator)
        test.put(models: (1...3).map { Fixture.model(id: "\($0)") })
        XCTAssertEqual(content.subtitle(for: .library), "3 model")
        XCTAssertNil(content.subtitle(for: .overview))
        content.select(.filaments)
        content.dismissSheet()
        content.status.open()
        XCTAssertEqual(coordinator.routes, [.tab(.filaments), .tab(.connection)])
        XCTAssertEqual(coordinator.dismissals, 1)
    }

    func testErrorSettingsOpenAndCloseTheError() {
        let app = TestApp().model, coordinator = FakeCoordinator()
        let content = content(app, coordinator)
        let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security")!
        app.feedback.show(error: "Yerel ağ izni yok", settings: settings)
        XCTAssertEqual(content.error, "Yerel ağ izni yok")
        XCTAssertTrue(content.hasErrorSettings)
        content.openErrorSettings()
        XCTAssertEqual(coordinator.opened, [settings])
        XCTAssertNil(content.error)
        XCTAssertFalse(content.hasErrorSettings)
    }

    func testWorkingWhileAnArchiveOperationRunsBlocksQuit() {
        let app = TestApp().model
        let content = content(app, FakeCoordinator())
        XCTAssertFalse(content.isWorking)
        app.busy = true
        XCTAssertTrue(content.isWorking)
    }

    func testToastReplacesPreviousOne() {
        let app = TestApp().model
        let content = content(app, FakeCoordinator())
        app.feedback.showToast("Bir")
        app.feedback.showToast("İki", info: true)
        XCTAssertEqual(content.toast, Feedback.Toast(text: "İki", isInfo: true))
    }

    private func content(_ app: AppModel, _ coordinator: FakeCoordinator) -> ContentViewModel {
        ContentViewModel(app: app, coordinator: coordinator)
    }
}
