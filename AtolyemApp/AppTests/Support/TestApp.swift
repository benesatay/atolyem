import Foundation
@testable import Atolyem
import AtolyemKit

/// Testlerin `AppModel`'i: sahte workspace, geçici UserDefaults suite'i ve katalog dosyası, bellekteki kayıt deposu. Kayıtlar
/// `store`'a konunca dinleyiciyle gelir; `loaded: false` ile dinleyiciler açılmaz ve kayıtlar yüklenmemiş kalır. Arşiv istenirse geçici klasörde açılır; `useArchive` çağrılmaz.
@MainActor final class TestApp {
    let workspace = FakeWorkspace()
    let defaults: UserDefaults
    let store = FakeRecordStore()
    let catalog: LocalCatalog
    let model: AppModel
    private let suite = "atolyem-tests-" + UUID().uuidString
    private var root: URL?
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("atolyem-catalog-" + UUID().uuidString)

    init(loaded: Bool = true) {
        defaults = UserDefaults(suiteName: suite)!
        TestLeftovers.add(suite: suite)
        TestLeftovers.add(folder: folder)
        catalog = LocalCatalog(file: folder.appendingPathComponent("catalog.json"))
        let feedback = Feedback()
        model = AppModel(feedback: feedback, workspace: workspace, defaults: defaults, catalog: catalog, data: RecordData(store: store, feedback: feedback, catalog: true),
                         records: { [store] _ in store }, cameraFolder: folder.appendingPathComponent("camera-frames"))
        if loaded { model.data.start() }
    }

    /// Kayıtlarda duran makaralar ve baskılar; dinleyici hemen iletir.
    func put(jobs: [PrintJob] = [], filaments: [Filament] = []) {
        store.put(jobs.map { $0 as any StoredRecord } + filaments.map { StoredFilament($0) as any StoredRecord })
    }

    /// Mac'teki katalog dosyasında duran modeller.
    func put(models: [CatalogModel]) {
        try! catalog.save { $0.models = models }
    }

    /// Kayıtlarda duran, kurallardan geçmiş yeni makara.
    @discardableResult
    func addFilament(brand: String, material: String, color: String, hex: String, profile: String = "", status: FilamentStatus = .available,
                     limits: FilamentLimits = FilamentLimits()) throws -> Filament {
        let spool = try FilamentRules.validated(Filament(id: Filament.newID(), brand: brand, material: material, color: color, hex: hex, profile: profile,
                                                         created: "", status: status, limits: limits))
        put(filaments: [spool])
        // Üretici aralığı makarada değil ürün belgesinde durur.
        if let product = FilamentProduct.changed(in: model.data.products, brand: brand, material: material, limits: limits) { store.put([product]) }
        return model.filaments.first { $0.id == spool.id } ?? spool
    }

    /// Arşive eklenen sürüm; kaydı uygulamanın yazdığı gibi kayıtlarda durur.
    @discardableResult
    func importVersion(project: String = "test", variant: String = "standart", model: String, sliced: String) async throws -> ArchiveVersion {
        let version = try await self.model.archive { try $0.importVersion(project: project, variant: variant, modelPath: model, slicedPath: sliced) }
        store.put([version])
        return version
    }

    /// `test` projesi olan boş arşiv; proje kaydı kayıtlardadır.
    func startArchive() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        self.root = root
        TestLeftovers.add(folder: root)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("projects/test"), withIntermediateDirectories: true)
        try "title_tr: Test\nstatus: accepted\n".write(to: root.appendingPathComponent("projects/test/manifest.yaml"), atomically: true, encoding: .utf8)
        store.put([Project(id: "test", name: "Test", status: "accepted")])
        model.root = root.path
        await model.start()
        guard model.booted else { throw ArchiveError(model.feedback.error ?? "Arşiv açılamadı") }
    }

    func tearDown() {
        if let root { try? FileManager.default.removeItem(at: root) }
        try? FileManager.default.removeItem(at: folder)
        defaults.removePersistentDomain(forName: suite)
    }
}
