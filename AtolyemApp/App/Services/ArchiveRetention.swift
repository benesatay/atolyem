import Foundation
import OSLog
import AtolyemKit

/// Ayar açıkken Git kurallarını yazar ve yerini yeni baskı alan sürümleri geri alınabilir temizlikle siler; kapalıyken arşive dokunmaz.
// İş kuralı: docs/memory-bank/print-builds.md (PB-12), kit reposunda.
@MainActor final class ArchiveRetention: ObservableObject {
    static let defaultsKey = "archiveRetention"
    @Published private(set) var enabled: Bool
    private weak var app: AppModel?
    private let defaults: UserDefaults
    private let retryInterval: TimeInterval
    private var running = false, again = false
    // Git'e gönderilmemiş bulunan son sürümler ve bulunduğu an; süre dolmadan yeniden sorulmaz, ağ her kayıt değişikliğinde yorulmaz.
    private var unpublished: [String: Date] = [:]
    private var reported: String?
    private let log = Logger(subsystem: "local.atolyem", category: "retention")

    init(app: AppModel, defaults: UserDefaults, retryInterval: TimeInterval = 600) {
        self.app = app
        self.defaults = defaults
        self.retryInterval = retryInterval
        enabled = defaults.bool(forKey: Self.defaultsKey)
    }

    func setEnabled(_ enabled: Bool) {
        self.enabled = enabled
        defaults.set(enabled, forKey: Self.defaultsKey)
        unpublished = [:]
        if enabled { Task { [weak self] in await self?.run() } }
    }

    /// Kayıtlar değişince çağrılır; sürerken gelen çağrı bittikten sonra bir kez daha çalıştırır.
    func run(now: Date = Date()) async {
        guard !running else { again = true; return }
        running = true
        defer { running = false }
        repeat {
            again = false
            await apply(now: now)
        } while again
    }

    /// Yenileme her 3 sn'de çağırır; yalnız Git'e gönderilmesi beklenen sürümün süresi dolduysa çalışır.
    func retryIfWaiting(now: Date = Date()) async {
        guard unpublished.values.contains(where: { now.timeIntervalSince($0) >= retryInterval }) else { return }
        await run(now: now)
    }

    private func apply(now: Date) async {
        guard enabled, let app, app.booted, let root = app.root, app.data.isLoaded, !app.data.versions.isEmpty else { return }
        let jobs = app.data.jobs
        let plan = RetentionRules.plan(versions: app.data.versions, jobs: jobs)
        do {
            let tracked = plan.tracked
            try await app.archive { try $0.writeGitRules(tracked: tracked) }
            var checked: Set<String> = [], published: Set<String> = []
            for latest in plan.superseded.map(\.by) where checked.insert(latest.id).inserted {
                if await isPublished(latest, root: root, app: app, now: now) { published.insert(latest.id) }
            }
            let ready = plan.superseded.filter { published.contains($0.by.id) }
            guard let cleanup = RetentionRules.cleanup(ready, jobs: jobs) else { return }
            try await app.cleanups.apply(cleanup)
            log.notice("removed=\(cleanup.versions.count) cleanup=\(cleanup.id, privacy: .public)")
            reported = nil
        } catch {
            let message = "Eski sürümler temizlenemedi: " + ArchiveError.describe(error)
            guard message != reported else { return }
            reported = message
            app.feedback.show(error: message)
        }
    }

    // Yeni son sürüm Git'e gönderilmeden eskiler silinmez; gönderilmemişse günlüğe yazılır ve süre dolunca yeniden sorulur.
    private func isPublished(_ latest: ArchiveVersion, root: String, app: AppModel, now: Date) async -> Bool {
        if let found = unpublished[latest.id], now.timeIntervalSince(found) < retryInterval { return false }
        let directory: String
        do {
            directory = try await app.archive { try $0.gitPath(of: latest) }
        } catch {
            unpublished[latest.id] = now
            log.error("waiting=\(latest.id, privacy: .public) reason=no_files")
            return false
        }
        let git = ArchiveGit(root: root)
        guard await Task.detached(operation: { git.isPublished(directory) }).value else {
            unpublished[latest.id] = now
            log.notice("waiting=\(latest.id, privacy: .public) reason=not_pushed")
            return false
        }
        unpublished[latest.id] = nil
        return true
    }
}
