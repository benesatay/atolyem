import Foundation

enum AppTab: String, CaseIterable, Identifiable {
    case preparation, overview, library, recommendations, versions, jobs, filaments, connection, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .preparation: "Baskı hazırla"
        case .overview: "Genel bakış"
        case .library: "Koleksiyonlar"
        case .recommendations: "Öneriler"
        case .versions: "Sürümler"
        case .jobs: "Baskılar"
        case .filaments: "Filamentlerim"
        case .connection: "Yazıcı"
        case .settings: "Ayarlar"
        }
    }

    var systemImage: String {
        switch self {
        case .preparation: "tray.and.arrow.down"
        case .overview: "house"
        case .library: "square.stack.3d.up"
        case .recommendations: "sparkles"
        case .versions: "shippingbox"
        case .jobs: "clock.arrow.circlepath"
        case .filaments: "paintpalette"
        case .connection: "printer"
        case .settings: "gearshape"
        }
    }

    /// Kenar çubuğundaki gruplar; her sekme tam bir grupta bulunur.
    static let sidebarGroups: [(title: String, tabs: [AppTab])] = [
        ("Keşfet", [.overview, .preparation, .library, .recommendations]),
        ("Arşiv", [.versions, .jobs]),
        ("Atölye", [.filaments, .connection, .settings]),
    ]
}
