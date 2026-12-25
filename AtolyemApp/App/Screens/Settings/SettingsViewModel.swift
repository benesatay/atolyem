import Foundation

@MainActor final class SettingsViewModel: ScreenModel {
    @Published private(set) var notifications: NotificationPermission?
    private let agent: AgentHost

    init(app: AppModel, agent: AgentHost, coordinator: (any Coordinator<AppRoute>)? = nil) {
        self.agent = agent
        super.init(app: app, coordinator: coordinator)
        forward(agent.objectWillChange)
        forward(app.retention.objectWillChange)
        forward(app.camera.lighting.objectWillChange)
    }

    var root: String? { app.root }
    var versionText: String { "Atölyem \(AppInfo.version)" }
    var agentAccess: Bool { agent.enabled }
    /// Kurulum komutundaki yol; uygulama paketi taşınırsa değişir.
    var agentCommand: String { "claude mcp add atolyem -- '\(Bundle.main.executablePath ?? "")' \(AgentBridge.argument)" }
    /// Codex'in `~/.codex/config.toml` girdisi; köprü aynıdır.
    var codexConfig: String {
        "[mcp_servers.atolyem]\ncommand = \"\(Bundle.main.executablePath ?? "")\"\nargs = [\"\(AgentBridge.argument)\"]"
    }

    func setAgentAccess(_ enabled: Bool) {
        agent.setEnabled(enabled)
    }

    var automaticLighting: Bool { app.camera.lighting.enabled }

    func setAutomaticLighting(_ enabled: Bool) {
        app.camera.lighting.setEnabled(enabled)
    }

    var keepsOnlyLatestPrint: Bool { app.retention.enabled }

    func setKeepsOnlyLatestPrint(_ enabled: Bool) {
        app.retention.setEnabled(enabled)
    }

    func useArchive(at url: URL) async {
        await app.useArchive(at: url)
    }

    var notificationStatus: String {
        switch notifications {
        case .allowed: "Açık"
        case .denied: "Kapalı · Sistem Ayarları'ndan açılır"
        case .notDetermined, nil: "Henüz izin verilmedi"
        }
    }

    var notificationAction: String? {
        switch notifications {
        case .allowed: nil
        case .denied: "Sistem Ayarları'nı aç"
        case .notDetermined, nil: "İzin ver"
        }
    }

    func loadNotifications() async {
        notifications = await app.workspace.notificationPermission()
    }

    /// Her sonuç kullanıcıya söylenir: izin penceresi bir kez çıkar, reddedilen izin yalnız Sistem Ayarları'ndan açılır.
    func requestNotifications() async {
        switch await app.workspace.notificationPermission() {
        case .allowed:
            showToast("Bildirimler zaten açık", info: true)
        case .denied:
            app.workspace.openNotificationSettings()
            showToast("Bildirimleri Sistem Ayarları > Bildirimler > Atölyem'den aç", info: true)
        case .notDetermined:
            do {
                let granted = try await app.workspace.requestNotifications()
                showToast(granted ? "Bildirimler açıldı" : "Bildirim izni verilmedi", info: !granted)
            } catch {
                show(error: "Bildirim izni istenemedi. Sistem Ayarları > Bildirimler > Atölyem'den aç.")
            }
        }
        await loadNotifications()
    }
}
