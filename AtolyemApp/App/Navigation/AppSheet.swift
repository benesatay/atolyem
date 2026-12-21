import Foundation
import AtolyemKit

enum AppSheet: Identifiable, Equatable {
    case newSpool(Filament)
    case importVersion
    case filamentCheck(PrintJob)
    case review(PrintJob)
    /// İş kimliği; tablalar ve beğeni.
    case build(String)
    case modelDetail(CatalogModel)
    /// `nil` yeni kayıt.
    case filament(Filament?)
    case sendToPrinter(PrintControlModel.SendRequest)
    /// Sürümün plakaları ve önizlemesi.
    case plates(ArchiveVersion)

    var id: String {
        switch self {
        case .newSpool(let template): "new-spool-" + template.id
        case .importVersion: "import"
        case .filamentCheck(let job): "filament-check-" + job.id
        case .review(let job): "review-" + job.id
        case .build(let id): "build-" + id
        case .modelDetail(let model): "model-" + model.id
        case .filament(let filament): "filament-" + (filament?.id ?? "new")
        case .sendToPrinter(let request): "send-" + request.id
        case .plates(let version): "plates-" + version.id
        }
    }

    static func == (lhs: AppSheet, rhs: AppSheet) -> Bool { lhs.id == rhs.id }
}
