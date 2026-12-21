import Foundation
import Combine
import AtolyemKit

@MainActor final class OverviewViewModel: ScreenModel {
    let printer: PrinterCardViewModel
    let camera: CameraCardViewModel
    let livePrint: LivePrintCardViewModel
    /// İşe bağlanamamış eski baskılar tek başına değerlendirilir.
    @Published private(set) var pendingReviews: [JobRowViewModel] = []
    @Published private(set) var reviewBuilds: [BuildRowViewModel] = []
    @Published private(set) var ongoingBuilds: [BuildRowViewModel] = []
    @Published private(set) var completedBuilds: [BuildRowViewModel] = []
    @Published private(set) var metrics: [MetricCardViewModel] = []
    private var updates: AnyCancellable?

    init(app: AppModel, control: PrintControlModel, coordinator: (any Coordinator<AppRoute>)? = nil) {
        printer = PrinterCardViewModel(app: app, control: control)
        camera = CameraCardViewModel(app: app)
        livePrint = LivePrintCardViewModel(app: app)
        super.init(app: app, coordinator: coordinator)
        _ = bind(printer)
        _ = bind(camera)
        _ = bind(livePrint)
        updates = Publishers.CombineLatest4(app.$builds, app.$versions, app.$jobs, app.$projects)
            .removeDuplicates { $0 == $1 }
            .sink { [weak self] in self?.show(builds: $0, versions: $1, jobs: $2, projects: $3) }
    }

    /// `@Published` yeni değeri atanmadan önce yayar; sayılar `app`'ten değil gelen değerlerden okunur.
    // İş kuralı: docs/memory-bank/print-builds.md (PB-05), kit reposunda.
    private func show(builds: [PrintBuild], versions: [ArchiveVersion], jobs: [PrintJob], projects: [Project]) {
        pendingReviews = jobs.filter(\.awaitsReview).prefix(3).map {
            bind(JobRowViewModel(job: $0, title: AppModel.title(for: $0, projects: projects, files: app.jobFiles)))
        }
        let listed = BuildText.listed(builds, jobs: jobs)
        let row = { (progress: BuildProgress) in
            self.bind(BuildRowViewModel(progress: progress, title: AppModel.projectName(progress.build.project, in: projects)))
        }
        reviewBuilds = listed.filter(\.awaitsReview).map(row)
        ongoingBuilds = listed.filter { !$0.isComplete }.map(row)
        completedBuilds = listed.filter { $0.isComplete && !$0.awaitsReview }.prefix(3).map(row)
        let counts = BuildRules.metrics(builds: builds, jobs: jobs)
        metrics = [
            MetricCardViewModel(title: "Devam eden iş", value: counts.ongoing, icon: "square.stack.3d.up", tab: .jobs),
            MetricCardViewModel(title: "Tamamlanan iş", value: counts.completed, icon: "checkmark.circle", tab: .jobs),
            MetricCardViewModel(title: "Baskı denemesi", value: counts.attempts, icon: "clock.arrow.circlepath", tab: .jobs),
            MetricCardViewModel(title: "Nihai sürüm", value: versions.filter(\.isFinal).count, icon: "checkmark.seal", tab: .versions),
        ].map(bind)
    }
}
