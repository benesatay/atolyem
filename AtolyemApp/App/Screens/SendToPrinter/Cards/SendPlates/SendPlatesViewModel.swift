import Foundation
import AtolyemKit

/// Yazdır sayfasında sürümün plakaları ve seçili plakanın katman önizlemesi. G-code büyük olduğundan önizleme kullanıcı açınca okunur.
@MainActor final class SendPlatesViewModel: CardModel {
    let gallery: PlateGalleryViewModel
    let toolpath: ToolpathPreviewViewModel
    @Published private(set) var showsToolpath = false
    private var plate: Int

    init(versionID: String, plate: Int, gallery: PlateGalleryViewModel, toolpath: ToolpathPreviewViewModel) {
        self.gallery = gallery
        self.toolpath = toolpath
        self.plate = plate
        super.init(id: versionID)
    }

    convenience init(version: ArchiveVersion, plate: Int, app: AppModel) {
        self.init(versionID: version.id, plate: plate, gallery: PlateGalleryViewModel(version: version, app: app),
                  toolpath: ToolpathPreviewViewModel(version: version, app: app))
    }

    func hideToolpath() {
        showsToolpath = false
    }

    func showToolpath() {
        showsToolpath = true
        toolpath.show(plate: plate)
    }

    /// Gönderilecek plaka değişince açık önizleme de o plakaya geçer.
    func select(_ plate: Int) {
        self.plate = plate
        if showsToolpath { toolpath.show(plate: plate) }
    }
}
