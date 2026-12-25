import Foundation
import AtolyemKit

/// Genel bakıştaki yazıcı kartı: bağlantı, makara, ilerleme, sıcaklıklar ve çalışan işin kontrolleri.
@MainActor final class PrinterCardViewModel: CardModel {
    private let app: AppModel
    private let control: PrintControlModel
    private let catalog: FilamentCatalog

    init(app: AppModel, control: PrintControlModel, catalog: FilamentCatalog = .studio) {
        self.app = app
        self.control = control
        self.catalog = catalog
        super.init(id: "printer")
        forward(control.objectWillChange)
    }

    private var report: PrinterReport { app.report }

    var isConnected: Bool { app.monitor.status == .connected }
    var status: StateLabel { StateLabel.live(app.monitor) }
    var connection: String { app.connection }
    /// Bağlı değilken son bilinen rapor varsa o gösterilir; hiç rapor yoksa bağlanma çağrısı.
    var needsConnection: Bool { !isConnected && report.isEmpty }
    var isPrinting: Bool { app.isPrinting }
    var lightOn: Bool? { control.lightOn }
    var changingLight: Bool { control.changingLight }
    func setLight(on: Bool) async { await control.setLight(on: on) }

    /// Harici makara için yazıcıya girilmiş filament; makarayı yazıcı algılamaz.
    var spoolName: String? { report.vt_tray.flatMap(catalog.name(for:)) }
    var spoolHex: String? { report.vt_tray?.tray_color }

    var jobName: String { report.subtask_name ?? report.gcode_file ?? "Baskı" }
    var progress: Double { report.mc_percent ?? 0 }
    var percentText: String { report.mc_percent.map { "%\(Int($0))" } ?? "–" }
    var remainingText: String? { report.mc_remaining_time.map { JobState.remainingText($0) } }
    var layerText: String? { JobState.layers(report) }
    var nozzle: String { Self.temperature(report.nozzle_temper) }
    var bed: String { Self.temperature(report.bed_temper) }

    private static func temperature(_ value: Double?) -> String { value.map { "\(Int($0))°" } ?? "–" }

    // MARK: - Kontroller

    var isPaused: Bool { report.gcode_state == "PAUSE" }
    var canPause: Bool { control.canPause }
    var canResume: Bool { control.canResume }
    var canStop: Bool { control.canStop }
    var isSending: Bool { control.working }
    var confirmingStop: Bool { control.confirmingStop }

    func connect() { onNavigate?(.tab(.connection)) }
    func pause() async { await control.pause() }
    func resume() async { await control.resume() }
    func requestStop() { control.requestStop() }
    func cancelStop() { control.cancelStop() }
    func confirmStop() async { await control.confirmStop() }
}
