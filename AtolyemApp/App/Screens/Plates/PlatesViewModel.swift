import Foundation
import AtolyemKit

/// Sürüm ayrıntısı: plakalar, seçili plakanın 3B modeli ve dilimlenmiş dosyanın katman önizlemesi, Studio'da açmadan.
@MainActor final class PlatesViewModel: ScreenModel {
    enum Mode: String, CaseIterable, Identifiable {
        case model = "Model"
        case layers = "Katmanlar"
        var id: Self { self }
    }

    let version: ArchiveVersion
    let gallery: PlateGalleryViewModel
    let model: ModelPreviewViewModel
    let preview: ToolpathPreviewViewModel
    @Published private(set) var selectedPlate: Int?
    @Published private(set) var mode = Mode.model

    init(version: ArchiveVersion, app: AppModel, gallery: PlateGalleryViewModel? = nil, model: ModelPreviewViewModel? = nil,
         preview: ToolpathPreviewViewModel? = nil) {
        self.version = version
        self.gallery = gallery ?? PlateGalleryViewModel(version: version, app: app)
        self.model = model ?? ModelPreviewViewModel(version: version, app: app)
        self.preview = preview ?? ToolpathPreviewViewModel(version: version, app: app)
        super.init(app: app)
        forward(self.gallery.objectWillChange)
        forward(self.model.objectWillChange)
    }

    var title: String { app.projectName(version.project) }
    var subtitle: String { version.label }
    /// Katmanlar yalnız dilimlenmiş dosyanın plakaları okunduysa vardır.
    var hasLayers: Bool { !gallery.plates.isEmpty }
    /// Dilimlenmiş dosya yoksa plaka modelin plakalarından seçilir.
    var modelPlates: [Int] { hasLayers ? [] : model.plateNumbers }

    /// Model ve plakalar birlikte okunur; plakalar okununca ilk plaka seçilir.
    func start() async {
        async let model: Void = self.model.load()
        await gallery.load()
        if selectedPlate == nil, let first = gallery.plates.first { select(first.number) }
        await model
        if selectedPlate == nil { selectedPlate = self.model.plate }
    }

    func select(_ plate: Int) {
        selectedPlate = plate
        model.show(plate: plate)
        if mode == .layers { preview.show(plate: plate) }
    }

    /// Katman önizlemesi G-code'u okur; yalnız istenince yüklenir.
    func setMode(_ mode: Mode) {
        self.mode = mode
        if mode == .layers, let selectedPlate { preview.show(plate: selectedPlate) }
    }
}
