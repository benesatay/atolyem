import Foundation
import AtolyemKit

/// Mac uygulamasının gidebileceği yerler: kenar çubuğu sekmesi ya da sheet.
enum AppRoute: Equatable {
    case pendingFilamentChecks([PrintJob], restore: Bool)
    /// `build` yalnız son tablası basılıp beğeni bekleyen iştir; işe bağlı baskı tek başına sorulmaz (PB-05).
    case printFinished(PrintJob, build: String?)
    case tab(AppTab)
    case sheet(AppSheet)
}
