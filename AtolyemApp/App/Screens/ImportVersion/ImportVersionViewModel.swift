import Foundation
import AtolyemKit

@MainActor final class ImportVersionViewModel: ScreenModel {
    /// Proje seçicide "Yeni proje" satırının etiketi; gerçek proje kimlikleri `[a-z0-9_]` olduğu için çakışmaz.
    static let newProjectTag = "+new"

    @Published var project: String
    @Published var newProjectName = ""
    @Published var variant = "standart"
    @Published private(set) var modelPath = ""
    @Published private(set) var slicedPath = ""
    @Published var source = ""
    @Published var note = ""
    @Published var confirmed = false
    /// Dilimlenmiş dosyanın eldeki makaralara göre bulguları; engel varsa kayıt yapılmaz.
    @Published private(set) var filamentFindings: [FilamentFinding] = []

    init(app: AppModel) {
        project = app.projects.first?.id ?? Self.newProjectTag
        super.init(app: app)
    }

    var projects: [Project] { app.projects }

    var isNewProject: Bool { project == Self.newProjectTag }

    /// Yeni projenin klasör adı; arşiv kimlikleri ASCII olduğu için addan türetilir ve var olanlarla çakışmaz.
    var newProjectID: String { ProjectName.uniqueID(for: newProjectName, taken: Set(app.projects.map(\.id))) }

    var canSave: Bool {
        confirmed && !modelPath.isEmpty && !slicedPath.isEmpty && !isBusy && filamentFindings.blocking.isEmpty
            && (isNewProject ? !newProjectID.isEmpty : !project.isEmpty)
    }
    var modelFileName: String? { modelPath.isEmpty ? nil : URL(fileURLWithPath: modelPath).lastPathComponent }
    var slicedFileName: String? { slicedPath.isEmpty ? nil : URL(fileURLWithPath: slicedPath).lastPathComponent }

    func useModelFile(_ path: String) { modelPath = path }
    func useSlicedFile(_ path: String) { slicedPath = path; filamentFindings = [] }

    /// Dosyanın her kullanılan yuvasına profili ve üretici aralığı tutan bir makara aranır.
    // İş kuralı: docs/memory-bank/filament-settings.md (FS-04).
    @discardableResult func checkFilaments() async -> Bool {
        let path = slicedPath
        let inventory = app.filaments
        guard !path.isEmpty, let findings = await app.perform({ _ in try SlicedFilaments(path: path).findings(inventory: inventory) }) else { return false }
        guard path == slicedPath else { return false }
        filamentFindings = findings
        return findings.blocking.isEmpty
    }

    /// Yeni proje ilk sürümüyle birlikte açılır; kayıt başarılıysa `true`, sheet ancak o zaman kapanır.
    // İş kuralı: docs/memory-bank/print-builds.md (PB-09).
    func save() async -> Bool {
        guard await checkFilaments() else {
            if !filamentFindings.blocking.isEmpty { show(error: filamentFindings.blocking.map(\.message).joined(separator: "\n")) }
            return false
        }
        guard app.recordsReady() else { return false }
        let variant = self.variant, model = modelPath, sliced = slicedPath, source = self.source, note = self.note
        if isNewProject {
            let id = newProjectID, title = newProjectName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let created = await app.perform({ store in
                try store.createProject(id: id, title: title) { project in
                    try store.importVersion(project: project.id, variant: variant, modelPath: model, slicedPath: sliced, source: source, note: note)
                }
            }), await app.save(newProject: created.project, version: created.result) else { return false }
            project = created.project.id
        } else {
            let project = self.project
            guard let version = await app.perform({ try $0.importVersion(project: project, variant: variant, modelPath: model, slicedPath: sliced, source: source, note: note) }),
                  await app.save(versions: [version]) else { return false }
        }
        showToast("Sürüm arşivlendi")
        return true
    }
}
