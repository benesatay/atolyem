import XCTest
@testable import Atolyem

@MainActor
final class ArchiveAccessTests: XCTestCase {
    private let home = "/Users/test"

    func testUnreadableArchiveExplainsFolderPermissionInsteadOfMissingProjects() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("atolyem-locked-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("projects"), withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: root.path)
        addTeardownBlock {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: root.path)
            try? FileManager.default.removeItem(at: root)
        }
        let test = TestApp()
        test.model.root = root.path
        await test.model.start()
        XCTAssertFalse(test.model.booted)
        XCTAssertEqual(test.model.feedback.error, ArchiveAccess.failure(for: Self.posix(EACCES), root: root.path, home: home)?.message)
        XCTAssertNil(test.model.feedback.errorSettings)
    }

    func testPrivacyDenialNamesTheProtectedFolderAndOpensFilesAndFolders() throws {
        let failure = try XCTUnwrap(ArchiveAccess.failure(for: Self.posix(EPERM), root: home + "/Desktop/Atolyem/atolyem-arsiv", home: home))
        XCTAssertTrue(failure.message.contains("Dosyalar ve Klasörler’de Atölyem’in altındaki Masaüstü seçeneğini"))
        XCTAssertEqual(failure.settings, ArchiveAccess.filesAndFoldersSettings)
    }

    func testOtherErrorsKeepTheArchiveMessage() {
        XCTAssertNil(ArchiveAccess.failure(for: Self.posix(ENOENT), root: home + "/arsiv", home: home))
        XCTAssertNil(ArchiveAccess.failure(for: CocoaError(.fileReadUnknown), root: home + "/arsiv", home: home))
        XCTAssertNil(ArchiveAccess.failure(root: FileManager.default.temporaryDirectory.path))
    }

    func testProtectedFolderFollowsTheArchiveLocation() {
        XCTAssertEqual(ArchiveAccess.protectedFolder(root: home + "/Desktop", home: home), "Masaüstü")
        XCTAssertEqual(ArchiveAccess.protectedFolder(root: home + "/Documents/arsiv", home: home), "Belgeler")
        XCTAssertEqual(ArchiveAccess.protectedFolder(root: home + "/Downloads/arsiv", home: home), "İndirilenler")
        XCTAssertEqual(ArchiveAccess.protectedFolder(root: home + "/DesktopArsiv", home: home), "arşivin bulunduğu klasör")
    }

    /// `contentsOfDirectory`'nin attığı biçim: Cocoa hatası, altında POSIX kodu.
    private static func posix(_ code: Int32) -> Error {
        NSError(domain: NSCocoaErrorDomain, code: CocoaError.fileReadNoPermission.rawValue,
                userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(code))])
    }
}
