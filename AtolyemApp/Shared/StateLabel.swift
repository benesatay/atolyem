import Foundation
import AtolyemKit

/// Yazıcının ve arşivdeki işin durum kodunun kullanıcıya gösterilen adı.
struct StateLabel: Equatable {
    enum Tone { case active, positive, warning, negative, neutral }

    let text: String
    let tone: Tone

    /// `gcode_state`; `nil` henüz rapor gelmediği anlamındadır.
    static func printer(_ state: String?) -> StateLabel {
        switch state {
        case "RUNNING": StateLabel(text: "Basılıyor", tone: .active)
        case "PREPARE": StateLabel(text: "Hazırlanıyor", tone: .active)
        case "PAUSE": StateLabel(text: "Duraklatıldı", tone: .warning)
        case "FINISH": StateLabel(text: "Bitti", tone: .positive)
        case "FAILED": StateLabel(text: "Yarıda kaldı", tone: .negative)
        case "IDLE": StateLabel(text: "Boşta", tone: .neutral)
        default: StateLabel(text: "Bilinmiyor", tone: .neutral)
        }
    }

    /// Yazıcının şu anki durumu. Bitiş durumu yeni baskıya kadar raporda kaldığı için boştaki yazıcı "Çevrimiçi"dir.
    static func live(_ monitor: MonitorState) -> StateLabel {
        switch monitor.status {
        case .disconnected: return StateLabel(text: "Çevrimdışı", tone: .neutral)
        case .connecting: return StateLabel(text: "Bağlanıyor", tone: .active)
        case .error: return StateLabel(text: "Erişilemiyor", tone: .negative)
        case .connected:
            if monitor.stale { return StateLabel(text: "Yanıt bekleniyor", tone: .warning) }
            let state = monitor.data.gcode_state ?? ""
            return JobState.stoppable.contains(state) ? printer(state) : StateLabel(text: "Çevrimiçi", tone: .positive)
        }
    }

    /// `PrintJob.state`: gözlenen işte yazıcı durumu, durdurulan işte `CANCELLED`, yazıcının henüz başlatmadığı gönderimde `sent`.
    static func job(_ state: String) -> StateLabel {
        switch state {
        case PrintJob.cancelledState: StateLabel(text: "İptal", tone: .neutral)
        case PrintJob.sentState: StateLabel(text: "Gönderildi", tone: .active)
        default: printer(state)
        }
    }

    static func verdict(_ verdict: Verdict) -> StateLabel {
        switch verdict {
        case .final: StateLabel(text: "Beğendim", tone: .positive)
        case .revise: StateLabel(text: "Beğenmedim", tone: .warning)
        case .failed: StateLabel(text: "Başarısız", tone: .negative)
        }
    }
}
