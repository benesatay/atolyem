import Foundation

/// Sistem uygulamalarına giden yol: Finder, Bambu Studio, pano ve bildirimler. View model'ler AppKit görmez;
/// testler sahtesini verir.
@MainActor protocol Workspace: AnyObject {
    /// Dosya yoksa Finder hiçbir şey göstermez; o zaman `false`.
    func reveal(_ path: String) -> Bool
    func openInStudio(_ path: String) async throws
    func launchStudioInBackground()
    func copy(_ text: String)
    func notificationPermission() async -> NotificationPermission
    /// İzin penceresini gösterir; kullanıcı izin verdiyse `true`.
    func requestNotifications() async throws -> Bool
    func openNotificationSettings()
    func notify(title: String, body: String, id: String)
}
