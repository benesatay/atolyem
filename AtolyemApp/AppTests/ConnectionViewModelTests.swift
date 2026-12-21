import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class ConnectionViewModelTests: XCTestCase {
    private var test: TestApp!
    /// Anahtar Zinciri yerine sertifika özetleri; hesap `pin:<ip>:<seri>`.
    private var pins: [String: String] = [:]

    override func setUp() async throws {
        test = TestApp()
        pins = [:]
    }

    override func tearDown() async throws {
        test.tearDown()
    }

    private func makeViewModel(storedCode: @escaping (String) -> String? = { _ in nil }) -> ConnectionViewModel {
        ConnectionViewModel(app: test.model, defaults: test.defaults, storedCode: storedCode,
                            readPin: { [unowned self] in pins[$0] }, writePin: { [unowned self] in pins[$1] = $0 })
    }

    func testPrinterFieldsPersistInInjectedDefaults() {
        let connection = makeViewModel()
        XCTAssertFalse(connection.canInspect)
        connection.ip = "192.0.2.10"
        connection.serial = "TESTSERIAL01"
        XCTAssertTrue(connection.canInspect)
        XCTAssertEqual(makeViewModel().ip, "192.0.2.10")
        XCTAssertEqual(test.defaults.string(forKey: "printerSerial"), "TESTSERIAL01")
        test.model.busy = true
        XCTAssertFalse(connection.canInspect)
    }

    func testConnectNeedsPairedCertificate() {
        let connection = makeViewModel()
        connection.ip = "192.0.2.10"
        connection.serial = "TESTSERIAL01"
        XCTAssertFalse(connection.isPaired)
        XCTAssertFalse(connection.canConnect)
        connection.connect()
        XCTAssertEqual(test.model.feedback.error, "Önce sertifikayı okuyup cihazla eşleyin.")
        XCTAssertNil(test.model.channel)
        pins["pin:192.0.2.10:TESTSERIAL01"] = String(repeating: "0", count: 64)
        connection.serial = "TESTSERIAL01"
        XCTAssertTrue(connection.isPaired)
        XCTAssertTrue(connection.canConnect)
        XCTAssertNil(test.defaults.object(forKey: "pin:192.0.2.10:TESTSERIAL01"), "özet UserDefaults'a yazılmaz")
    }

    func testPinIsNotAcceptedWithoutInspection() {
        let connection = makeViewModel()
        connection.ip = "192.0.2.10"
        connection.serial = "TESTSERIAL01"
        connection.acceptPin()
        XCTAssertFalse(connection.isPaired)
        XCTAssertNil(test.model.feedback.toast)
        connection.cancelPairing()
        XCTAssertFalse(connection.showPairing)
    }

    func testConnectionTextFollowsMonitor() {
        let connection = makeViewModel()
        XCTAssertFalse(connection.isConnectedOrConnecting)
        test.model.monitor = Fixture.monitor("IDLE")
        XCTAssertTrue(connection.isConnectedOrConnecting)
        XCTAssertEqual(connection.connection, "Bağlı · canlı")
        XCTAssertNil(connection.monitorError)
        test.model.disconnect()
        XCTAssertEqual(connection.connection, "Bağlı değil")
    }

    /// Test adresi özel ağda olmadığı için bağlantı denemesi `PrinterMonitor` kurulurken reddedilir; ağa ve
    /// Anahtar Zinciri'ne gidilmez.
    func testSavedPrinterIsConnectedAtLaunchOnlyWhenPairedWithStoredCode() {
        var code: String?
        let connection = makeViewModel(storedCode: { _ in code })
        connection.ip = "192.0.2.10"
        connection.serial = "TESTSERIAL01"
        connection.connectSaved()
        XCTAssertNil(test.model.feedback.error)

        pins["pin:192.0.2.10:TESTSERIAL01"] = String(repeating: "0", count: 64)
        connection.serial = "TESTSERIAL01"
        connection.connectSaved()
        XCTAssertNil(test.model.feedback.error)

        code = "12345678"
        connection.connectSaved()
        XCTAssertEqual(test.model.feedback.error, PrinterError.invalidAddress.errorDescription)
        XCTAssertNil(test.model.channel)
    }

    func testStoredCodeIsShownAndItsRemovalConfirmed() {
        var stored: [String: String] = ["192.0.2.10:TESTSERIAL01": "12345678"]
        var deleteWorks = true
        let connection = ConnectionViewModel(app: test.model, defaults: test.defaults, storedCode: { stored[$0] },
                                             deleteCode: { if deleteWorks { stored[$0] = nil } })
        XCTAssertFalse(connection.hasStoredCode)
        connection.ip = "192.0.2.10"
        connection.serial = "TESTSERIAL01"
        XCTAssertTrue(connection.hasStoredCode)

        deleteWorks = false
        connection.forgetStoredCode()
        XCTAssertTrue(connection.hasStoredCode)
        XCTAssertEqual(test.model.feedback.error, "Kayıtlı erişim kodu silinemedi. Anahtar Zinciri Erişimi'nde local.atolyem.printer kaydını sil.")

        deleteWorks = true
        test.model.channel = FakeChannel()
        test.model.monitor = Fixture.monitor("IDLE")
        connection.forgetStoredCode()
        XCTAssertNil(test.model.channel)
        XCTAssertEqual(test.model.monitor.status, .disconnected)
        XCTAssertFalse(connection.hasStoredCode)
        XCTAssertEqual(test.model.feedback.toast?.text, "Kayıtlı erişim kodu silindi")
    }

    func testLocalNetworkRefusalOffersItsSetting() {
        let coordinator = FakeCoordinator()
        let connection = ConnectionViewModel(app: test.model, coordinator: coordinator, defaults: test.defaults, storedCode: { _ in nil })
        var state = MonitorState.disconnected
        state.status = .error
        state.error = PrinterError.timeout.errorDescription ?? ""
        test.model.monitor = state
        XCTAssertNil(connection.monitorErrorSettings)
        state.error = PrinterError.localNetworkDenied.errorDescription ?? ""
        test.model.monitor = state
        XCTAssertEqual(connection.monitorErrorSettings, ExternalLinks.localNetworkSettings)
        connection.openMonitorErrorSettings()
        XCTAssertEqual(coordinator.opened, [ExternalLinks.localNetworkSettings])
        coordinator.opens = false
        connection.openMonitorErrorSettings()
        XCTAssertEqual(test.model.feedback.error, "Sistem Ayarları açılamadı. Gizlilik ve Güvenlik → Yerel Ağ'dan Atölyem'i aç.")
    }
}
