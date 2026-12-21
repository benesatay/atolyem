import Foundation
import Combine
import AtolyemKit

@MainActor final class JobsViewModel: ScreenModel {
    @Published private(set) var rows: [JobRowViewModel] = []
    @Published private(set) var builds: [BuildRowViewModel] = []
    private var updates: AnyCancellable?

    override init(app: AppModel, coordinator: (any Coordinator<AppRoute>)? = nil) {
        super.init(app: app, coordinator: coordinator)
        updates = Publishers.CombineLatest4(app.$jobs, app.$projects, app.$jobFiles, app.$builds)
            .removeDuplicates { $0 == $1 }
            .sink { [weak self] in self?.show($0, projects: $1, files: $2, builds: $3) }
    }

    var pendingFilamentJobs: [PrintJob] { app.pendingFilamentJobs }
    func title(for job: PrintJob) -> String { app.title(for: job) }
    func checkFilaments(_ job: PrintJob) { coordinator?.show(.sheet(.filamentCheck(job))) }

    /// Eski "baskıyı hazırla" kayıtları gerçek baskı değildir; listede gösterilmez.
    private func show(_ jobs: [PrintJob], projects: [Project], files: [String: String], builds: [PrintBuild]) {
        rows = jobs.filter(\.isAttempt).map { job in
            let plate = job.build_id.flatMap { id in builds.first { $0.id == id } }.map { build in
                job.build_plate.flatMap(build.plate)?.title ?? "Tablası bilinmiyor"
            }
            return bind(JobRowViewModel(job: job, title: AppModel.title(for: job, projects: projects, files: files), plate: plate))
        }
        self.builds = BuildText.listed(builds, jobs: jobs).map {
            bind(BuildRowViewModel(progress: $0, title: AppModel.projectName($0.build.project, in: projects)))
        }
    }
}
