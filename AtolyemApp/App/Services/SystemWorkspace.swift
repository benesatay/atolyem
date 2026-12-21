import AppKit
import UserNotifications
import AtolyemKit

@MainActor final class SystemWorkspace: Workspace {
    func reveal(_ path: String) -> Bool {
        guard FileManager.default.fileExists(atPath: path) else { return false }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        return true
    }

    func openInStudio(_ path: String) async throws {
        guard FileManager.default.fileExists(atPath: ExternalLinks.bambuStudio.path) else { throw AppFailure(message: "Bambu Studio /Applications altında bulunamadı.") }
        try await NSWorkspace.shared.open([URL(fileURLWithPath: path)], withApplicationAt: ExternalLinks.bambuStudio, configuration: NSWorkspace.OpenConfiguration())
    }

    /// Studio kapalıyken "Open in Bambu Studio" modeli açmıyor (ölçüldü); model sayfası açılırken Studio arka planda başlar.
    func launchStudioInBackground() {
        guard NSRunningApplication.runningApplications(withBundleIdentifier: ExternalLinks.bambuStudioBundleID).isEmpty,
              FileManager.default.fileExists(atPath: ExternalLinks.bambuStudio.path) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.openApplication(at: ExternalLinks.bambuStudio, configuration: configuration)
    }

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func notificationPermission() async -> NotificationPermission {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .notDetermined
        case .denied: .denied
        default: .allowed
        }
    }

    func requestNotifications() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    /// Reddedilen izin yeniden sorulamaz; yalnız Sistem Ayarları'ndaki Bildirimler bölümünden açılır.
    func openNotificationSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }

    func notify(title: String, body: String, id: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }
}
