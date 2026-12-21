import Foundation

/// Kenar çubuğunun altındaki yazıcı özeti; dokununca yazıcı ekranına gider.
@MainActor final class PrinterStatusViewModel: CardModel {
    enum Tone { case live, waiting, failed, idle }

    private let app: AppModel

    init(app: AppModel) {
        self.app = app
        super.init(id: "printer-status")
        forward(app.objectWillChange)
    }

    var detail: String {
        let state = StateLabel.live(app.monitor).text
        guard app.monitor.status == .connected, !app.monitor.stale, app.isPrinting, let percent = app.report.mc_percent else { return state }
        return "\(state) · %\(Int(percent))"
    }

    var tone: Tone {
        switch app.monitor.status {
        case .connected: app.monitor.stale ? .waiting : .live
        case .connecting: .waiting
        case .error: .failed
        case .disconnected: .idle
        }
    }

    func open() { onNavigate?(.tab(.connection)) }
}
