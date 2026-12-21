import XCTest

/// Testlerin açtığı UserDefaults suite'lerini ve geçici klasörleri test paketi bitince siler; testin `tearDown` çağırmasına bağlı kalmaz.
final class TestLeftovers: NSObject, XCTestObservation {
    private static var suites: [String] = []
    private static var folders: [URL] = []
    private static let observer: TestLeftovers = {
        let observer = TestLeftovers()
        XCTestObservationCenter.shared.addTestObserver(observer)
        return observer
    }()

    static func add(suite: String) {
        _ = observer
        suites.append(suite)
    }

    static func add(folder: URL) {
        _ = observer
        folders.append(folder)
    }

    func testBundleDidFinish(_ testBundle: Bundle) {
        let preferences = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences")
        Self.suites.forEach { UserDefaults.standard.removePersistentDomain(forName: $0) }
        UserDefaults.standard.synchronize()
        // removePersistentDomain boş plist dosyasını yerinde bırakır; dosya, bekleyen yazımlar bittikten sonra silinir.
        Self.suites.forEach { try? FileManager.default.removeItem(at: preferences.appendingPathComponent($0 + ".plist")) }
        Self.folders.forEach { try? FileManager.default.removeItem(at: $0) }
    }
}
