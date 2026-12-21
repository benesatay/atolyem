import Foundation
import Combine
import AtolyemKit

@MainActor final class VersionsViewModel: ScreenModel {
    @Published private(set) var sections: [VersionSection] = []
    /// Silinmeden önce onay bekleyen sürüm; silme geri alınamaz, kullanıcı onaylamadan dosyalar silinmez.
    @Published private(set) var deleting: VersionRowViewModel?
    /// Sürümü, işi ve baskısı olmayan projeler; yalnız bunlar silinebilir (kit PB-09).
    @Published private(set) var emptyProjects: [Project] = []
    /// Silinmeden önce onay bekleyen proje.
    @Published private(set) var deletingProject: Project?
    /// Ajanın geri alınabilir temizlikleri, en yeni önce (kit PB-10).
    @Published private(set) var cleanups: [Cleanup] = []
    private let control: PrintControlModel
    private var updates: AnyCancellable?
    private var cleanupUpdates: AnyCancellable?

    init(app: AppModel, control: PrintControlModel, coordinator: (any Coordinator<AppRoute>)? = nil) {
        self.control = control
        super.init(app: app, coordinator: coordinator)
        updates = Publishers.CombineLatest4(app.$versions, app.$projects, app.$jobs, app.$builds)
            .removeDuplicates { $0 == $1 }
            .sink { [weak self] in self?.show($0, projects: $1, jobs: $2, builds: $3) }
        cleanupUpdates = app.data.$cleanups.sink { [weak self] in self?.cleanups = $0 }
    }

    enum Layout { case date, projects, jobs }
    @Published var layout = Layout.date
    @Published var browser = VersionBrowser()
    @Published private var selectedID: String?

    func select(_ row: VersionRowViewModel) { selectedID = row.id }

    var matches: [VersionRowViewModel] {
        var seen = Set<String>()
        return rows.filter {
            seen.insert($0.id).inserted && browser.matches($0.version, name: $0.projectName,
                filament: VersionBrowser.filament($0.version, spools: app.filaments))
        }.sorted { browser.precedes($0.version, $1.version) }
    }

    func selection(in results: [VersionRowViewModel]) -> VersionRowViewModel? {
        results.first { $0.id == selectedID } ?? results.first
    }

    func siblings(of row: VersionRowViewModel) -> [VersionRowViewModel] {
        var seen = Set<String>()
        let order = VersionBrowser()
        return rows.filter { $0.version.project == row.version.project && seen.insert($0.id).inserted }
            .sorted { order.precedes($0.version, $1.version) }
    }

    func projects(in results: [VersionRowViewModel]) -> [[VersionRowViewModel]] {
        let groups = Dictionary(grouping: results) { $0.version.project }
        var seen = Set<String>()
        return results.compactMap { seen.insert($0.version.project).inserted ? groups[$0.version.project] : nil }
    }

    var rows: [VersionRowViewModel] { sections.flatMap(\.rows) }
    var hasLooseVersionsOnly: Bool { sections.allSatisfy { $0.header == nil } }

    /// `@Published` yeni değeri atanmadan önce yayar; listeler gelen değerlerden okunur, değişmeyen sürümün satırı korunur.
    // İş kuralı: docs/memory-bank/print-builds.md (PB-07), kit reposunda.
    private func show(_ versions: [ArchiveVersion], projects: [Project], jobs: [PrintJob], builds: [PrintBuild]) {
        emptyProjects = projects.filter { project in
            !versions.contains { $0.project == project.id } && !builds.contains { $0.project == project.id } && !jobs.contains { $0.project == project.id }
        }
        let existing = Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        sections = BuildRules.groups(versions: versions, builds: builds, jobs: jobs).map { group in
            let rows = group.versions.map { item in
                let name = AppModel.projectName(item.version.project, in: projects)
                if let row = existing[item.id], row.version == item.version, row.projectName == name, row.buildID == group.progress?.id,
                   row.plate == item.plate { return row }
                let row = bind(VersionRowViewModel(version: item.version, projectName: name, buildID: group.progress?.id, plate: item.plate,
                                                   app: app, control: control))
                row.onRequestDelete = { [weak self] in self?.deleting = $0 }
                return row
            }
            let header = group.progress.map { bind(BuildRowViewModel(progress: $0, title: AppModel.projectName($0.build.project, in: projects))) }
            return VersionSection(id: group.id, header: header, rows: rows)
        }
    }

    func cancelDeletion() { deleting = nil }
    /// Sil düğmesine basılınca sistem önce sunumu kapatır ve `deleting` temizlenir; silinecek satır sunumdan gelir.
    func confirmDeletion(_ row: VersionRowViewModel) async {
        deleting = nil
        await row.confirmDelete()
    }

    /// Onay sorusunu açar; sürümü ya da baskısı olan proje için açılmaz.
    // İş kuralı: docs/memory-bank/print-builds.md (PB-09), kit reposunda.
    @discardableResult
    func requestDeletion(of project: Project) -> Bool {
        guard emptyProjects.contains(where: { $0.id == project.id }) else { return false }
        deletingProject = project
        return true
    }
    func cancelProjectDeletion() { deletingProject = nil }
    /// Klasör kayıttan önce silinir; kayıt silinemezse ikinci denemede klasör yoktur ve yalnız kayıt silinir.
    func confirmDeletion(_ project: Project) async {
        deletingProject = nil
        do { try app.data.ready() } catch { show(error: (error as? AppFailure)?.message ?? AppFailure.describe(error)); return }
        let id = project.id, versions = app.versions
        guard await app.perform({ try $0.removeEmptyProject(id, versions: versions) }) != nil else { return }
        do { try await app.data.deleteProject(id) } catch {
            return show(error: "Proje kaydı kayıtlardan silinemedi: " + ((error as? AppFailure)?.message ?? AppFailure.describe(error)))
        }
        showToast("Proje silindi")
    }

    func cleanupTitle(_ cleanup: Cleanup) -> String { CleanupText.title(cleanup) }
    func cleanupDetail(_ cleanup: Cleanup) -> String { CleanupText.detail(cleanup, projects: app.projects) }

    /// Kayıtlar geri yazılır, dosyalar arşivin çöpünden yerine konur.
    // İş kuralı: docs/memory-bank/print-builds.md (PB-10), kit reposunda.
    func undo(_ cleanup: Cleanup) async {
        do { try await app.cleanups.undo(cleanup.id) } catch {
            return show(error: "Temizlik geri alınamadı: " + ((error as? AppFailure)?.message ?? ArchiveError.describe(error)))
        }
        showToast(CleanupText.undone)
    }

    func importFile() { coordinator?.show(.sheet(.importVersion)) }
}
