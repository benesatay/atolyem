import Foundation
@testable import Atolyem

/// Finder, Studio, pano ve bildirim isteklerini sistem uygulamalarına gitmeden kaydeder.
@MainActor final class FakeWorkspace: Workspace {
    private(set) var revealed: [String] = []
    private(set) var studioFiles: [String] = []
    private(set) var copied: [String] = []
    private(set) var notifications: [String] = []
    private(set) var studioLaunches = 0
    private(set) var notificationRequests = 0
    private(set) var notificationSettingsOpened = 0
    var permission = NotificationPermission.notDetermined
    var grantsPermission = true
    var permissionError: Error?
    var studioError: Error?

    var revealFinds = true

    func reveal(_ path: String) -> Bool {
        revealed.append(path)
        return revealFinds
    }
    func openInStudio(_ path: String) async throws {
        if let studioError { throw studioError }
        studioFiles.append(path)
    }
    func launchStudioInBackground() { studioLaunches += 1 }
    func copy(_ text: String) { copied.append(text) }
    func notificationPermission() async -> NotificationPermission { permission }
    func requestNotifications() async throws -> Bool {
        notificationRequests += 1
        if let permissionError { throw permissionError }
        permission = grantsPermission ? .allowed : .denied
        return grantsPermission
    }
    func openNotificationSettings() { notificationSettingsOpened += 1 }
    func notify(title: String, body: String, id: String) { notifications.append(id) }
}
