import XCTest
@testable import Atolyem

@MainActor
final class SettingsViewModelTests: XCTestCase {
    private func makeSettings(_ test: TestApp) -> SettingsViewModel {
        SettingsViewModel(app: test.model, agent: AgentHost(defaults: test.defaults, feedback: test.model.feedback) { $0 })
    }

    func testAgentAccessIsOffByDefaultAndRemembered() {
        let test = TestApp(); defer { test.tearDown() }
        let settings = makeSettings(test)
        XCTAssertFalse(settings.agentAccess)
        settings.setAgentAccess(true)
        XCTAssertTrue(settings.agentAccess)
        XCTAssertTrue(makeSettings(test).agentAccess)
        XCTAssertTrue(settings.agentCommand.hasSuffix(" --agent-bridge"))
        XCTAssertTrue(settings.codexConfig.hasPrefix("[mcp_servers.atolyem]\ncommand = \""))
        XCTAssertTrue(settings.codexConfig.hasSuffix("\nargs = [\"--agent-bridge\"]"))
    }

    func testShowsArchiveRootAndVersion() {
        let test = TestApp()
        test.model.root = "/tmp/arsiv"
        let settings = makeSettings(test)
        XCTAssertEqual(settings.root, "/tmp/arsiv")
        XCTAssertTrue(settings.versionText.hasPrefix("Atölyem "))
    }

    func testGrantedPermissionIsConfirmedAndShownAsOn() async {
        let test = TestApp()
        let settings = makeSettings(test)
        await settings.loadNotifications()
        XCTAssertEqual(settings.notificationAction, "İzin ver")
        await settings.requestNotifications()
        XCTAssertEqual(test.workspace.notificationRequests, 1)
        XCTAssertEqual(test.model.feedback.toast?.text, "Bildirimler açıldı")
        XCTAssertEqual(settings.notificationStatus, "Açık")
        XCTAssertNil(settings.notificationAction)
        await settings.requestNotifications()
        XCTAssertEqual(test.workspace.notificationRequests, 1)
        XCTAssertEqual(test.model.feedback.toast?.text, "Bildirimler zaten açık")
    }

    func testRefusedPermissionPointsToSystemSettings() async {
        let test = TestApp()
        test.workspace.grantsPermission = false
        let settings = makeSettings(test)
        await settings.requestNotifications()
        XCTAssertEqual(test.model.feedback.toast?.text, "Bildirim izni verilmedi")
        XCTAssertEqual(settings.notificationAction, "Sistem Ayarları'nı aç")
        await settings.requestNotifications()
        XCTAssertEqual(test.workspace.notificationRequests, 1)
        XCTAssertEqual(test.workspace.notificationSettingsOpened, 1)
        XCTAssertEqual(test.model.feedback.toast?.text, "Bildirimleri Sistem Ayarları > Bildirimler > Atölyem'den aç")
    }

    func testPermissionErrorIsShown() async {
        let test = TestApp()
        test.workspace.permissionError = AppFailure(message: "deneme")
        await makeSettings(test).requestNotifications()
        XCTAssertEqual(test.model.feedback.error, "Bildirim izni istenemedi. Sistem Ayarları > Bildirimler > Atölyem'den aç.")
    }

    /// Kit PB-12: yalnız son basılanı saklama varsayılan kapalıdır ve seçim hatırlanır.
    func testKeepingOnlyTheLatestPrintIsOffByDefaultAndRemembered() {
        let test = TestApp(); defer { test.tearDown() }
        let settings = makeSettings(test)
        XCTAssertFalse(settings.keepsOnlyLatestPrint)
        settings.setKeepsOnlyLatestPrint(true)
        XCTAssertTrue(settings.keepsOnlyLatestPrint)
        XCTAssertTrue(test.defaults.bool(forKey: ArchiveRetention.defaultsKey))
    }
}
