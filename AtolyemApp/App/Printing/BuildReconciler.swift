import Foundation
import AtolyemKit

/// İşe bağlanmamış eski baskıları, arşiv ve kayıtlar açıldıktan sonra bir kez işlerine bağlar; yazım düşerse sonraki açılışta yeniden dener.
// İş kuralı: docs/memory-bank/print-builds.md (PB-05), kit reposunda.
@MainActor final class BuildReconciler {
    private unowned let app: AppModel
    private var done = false

    init(app: AppModel) { self.app = app }

    func reset() { done = false }

    func run() async {
        let data = app.data
        guard app.booted, data.isLoaded, !done else { return }
        done = true
        let versions = data.versions, builds = data.builds, jobs = data.jobs
        guard let result = try? await app.archive({ $0.reconcileBuilds(versions: versions, builds: builds, jobs: jobs) }),
              !result.builds.isEmpty || !result.jobs.isEmpty else { return }
        do { try await data.write(jobs: result.jobs, builds: result.builds) } catch {
            done = false
            app.feedback.show(error: "Baskılar işlerine bağlanamadı: " + AppFailure.describe(error))
        }
    }
}
