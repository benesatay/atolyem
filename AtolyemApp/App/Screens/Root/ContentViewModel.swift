import Foundation

/// Pencerenin kökü: sekme ekranlarının view model'lerini pencere boyunca tutar, başlığı ve ortak hata/toast'u sunar.
@MainActor final class ContentViewModel: ScreenModel {
    let preparation: PreparationViewModel
    let control: PrintControlModel
    let status: PrinterStatusViewModel
    let overview: OverviewViewModel
    let library: LibraryViewModel
    let recommendations: RecommendationsViewModel
    let versions: VersionsViewModel
    let jobs: JobsViewModel
    let filaments: FilamentsViewModel
    let connection: ConnectionViewModel
    let settings: SettingsViewModel
    let agent: AgentHost

    init(app: AppModel, coordinator: any Coordinator<AppRoute>) {
        let control = PrintControlModel(app: app, coordinator: coordinator)
        self.control = control
        preparation = PreparationViewModel(app: app, control: control, coordinator: coordinator)
        status = PrinterStatusViewModel(app: app)
        overview = OverviewViewModel(app: app, control: control, coordinator: coordinator)
        library = LibraryViewModel(app: app, coordinator: coordinator)
        recommendations = RecommendationsViewModel(app: app, coordinator: coordinator)
        versions = VersionsViewModel(app: app, control: control, coordinator: coordinator)
        jobs = JobsViewModel(app: app, coordinator: coordinator)
        filaments = FilamentsViewModel(app: app, coordinator: coordinator)
        connection = ConnectionViewModel(app: app, coordinator: coordinator)
        let commands = AgentCommands(app: app, preparation: preparation, control: control, filaments: filaments, coordinator: coordinator)
        agent = AgentHost(defaults: app.defaults, feedback: app.feedback, archiveRoot: { app.root },
                          filamentEditor: AgentFilaments(app: app, filaments: filaments, coordinator: coordinator)) { await commands.handle($0) }
        settings = SettingsViewModel(app: app, agent: agent, coordinator: coordinator)
        super.init(app: app, coordinator: coordinator)
        _ = bind(status)
        forward(app.feedback.objectWillChange)
    }

    var isBooted: Bool { app.booted }
    var needsArchive: Bool { app.root == nil }
    var isWorking: Bool { app.busy || control.working || preparation.working }
    var error: String? { app.feedback.error }
    var hasErrorSettings: Bool { app.feedback.errorSettings != nil }
    var toast: Feedback.Toast? { app.feedback.toast }

    /// Yalnız koleksiyon ekranının başlığı altında bir satır vardır.
    func subtitle(for tab: AppTab) -> String? { tab == .library ? library.subtitle : nil }

    func reload() async { await app.reload() }

    func dismissError() { app.feedback.dismissError() }

    func openErrorSettings() {
        if let settings = app.feedback.errorSettings { coordinator?.open(settings) }
        dismissError()
    }

    func select(_ tab: AppTab) { coordinator?.show(.tab(tab)) }

    func dismissSheet() { coordinator?.dismiss() }
}
