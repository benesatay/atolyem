import Foundation
import AtolyemKit

/// Ajanın onaysız temizliği: dosyalar arşivin çöpüne, kayıtlar kayıt dosyasına; başka yoldan geri alınanı ve süresi dolanı `run` eşler.
// İş kuralı: docs/memory-bank/print-builds.md (PB-10), kit reposunda.
@MainActor final class AgentCleanups {
    private unowned let app: AppModel
    /// Çöpe taşınmış ama kayıt yazımı sürmekte olan temizlikler; `run` onları eşlemez.
    private var inFlight: Set<String> = []
    private var running = false, again = false
    /// Dosyaları yerine konamayan temizlik bir kez bildirilir.
    private var reported: Set<String> = []

    init(app: AppModel) { self.app = app }

    /// Hepsi ya da hiçbiri; kayıt yazımı düşerse dosyalar yerine konur.
    func clean(versionIDs: [String], projectIDs: [String]) async throws -> Cleanup {
        let data = app.data
        try data.ready()
        let cleanup = try CleanupRules.plan(versionIDs: versionIDs, projectIDs: projectIDs, versions: data.versions, projects: data.projects,
                                            jobs: data.jobs, builds: data.builds)
        try await apply(cleanup)
        return cleanup
    }

    /// Planlanmış temizliği uygular; saklama kuralının temizliği de geri alınabilsin diye bu yoldan geçer (PB-12).
    func apply(_ cleanup: Cleanup) async throws {
        let data = app.data
        try data.ready()
        inFlight.insert(cleanup.id)
        defer { inFlight.remove(cleanup.id) }
        try await app.archive { try $0.trash(cleanup) }
        do {
            try await data.write(cleanup: cleanup)
        } catch {
            _ = try? await app.archive { try $0.restoreTrash(id: cleanup.id) }
            throw error
        }
    }

    func undo(_ id: String) async throws {
        inFlight.insert(id)
        defer { inFlight.remove(id) }
        let cleanup = try await app.data.undo(cleanupID: id)
        try await app.archive { try $0.restoreTrash(id: cleanup.id) }
    }

    /// Kayıt listeleri her değişince çağrılır; sürerken gelen çağrı bittikten sonra bir kez daha çalıştırır.
    func run() async {
        guard !running else { again = true; return }
        running = true
        defer { running = false }
        repeat {
            again = false
            await reconcile()
        } while again
    }

    private func reconcile() async {
        let data = app.data
        guard app.booted, data.isLoaded, let trash = try? await app.archive({ try $0.trashEntries() }) else { return }
        let result = CleanupRules.reconcile(trash: trash.filter { !inFlight.contains($0.id) }, cloud: data.cleanups,
                                            versions: data.versions, projects: data.projects)
        for id in result.restore {
            do {
                try await app.archive { try $0.restoreTrash(id: id) }
            } catch {
                guard reported.insert(id).inserted else { continue }
                app.feedback.show(error: "Geri alınan temizliğin dosyaları yerine konamadı: " + ArchiveError.describe(error))
            }
        }
        for id in result.purge { _ = try? await app.archive { try $0.purgeTrash(id: id) } }
        let expired = result.expire.filter { !inFlight.contains($0) }
        if !expired.isEmpty { try? await data.expire(cleanupIDs: expired) }
    }
}
