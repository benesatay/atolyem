import Foundation
import AtolyemKit

/// Yazıcının `gcode_state`'ine göre hangi komutun geçerli olduğu.
enum JobState {
    /// Yazıcının yeni iş kabul ettiği durumlar.
    static let sendable: Set<String> = ["IDLE", "FINISH", "FAILED"]
    static let stoppable: Set<String> = ["RUNNING", "PREPARE", "PAUSE"]

    /// Yazıcı komutu onayladığında gösterilen kısa geri bildirim.
    static func confirmation(_ command: PrinterCommand) -> String {
        switch command {
        case .pause: "Baskı duraklatıldı"
        case .resume: "Baskı devam ediyor"
        case .stop: "Baskı durduruldu"
        case .projectFile: "Baskı gönderildi"
        case .chamberLight(let on): on ? "Işık açıldı" : "Işık kapatıldı"
        }
    }

    /// Toplam katman bilinmiyorsa `nil`.
    static func layers(_ report: PrinterReport) -> String? {
        guard let layer = report.layer_num, let total = report.total_layer_num, total > 0 else { return nil }
        return "Katman \(Int(layer))/\(Int(total))"
    }

    /// `mc_remaining_time` dakikadır.
    static func remaining(_ minutes: Double) -> String {
        Duration.seconds(Int(minutes) * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated).locale(Locale(identifier: "tr_TR")))
    }

    static func remainingText(_ minutes: Double, now: Date = Date(), calendar: Calendar = .current) -> String {
        "· \(remaining(minutes)) kaldı · bitiş \(finish(minutes, now: now, calendar: calendar))"
    }

    /// Bitiş bugün değilse "yarın" ya da gün adı eklenir.
    static func finish(_ minutes: Double, now: Date, calendar: Calendar) -> String {
        let end = now.addingTimeInterval(minutes * 60), locale = Locale(identifier: "tr_TR")
        var time = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: end)).day ?? 0
        switch days {
        case 0: return end.formatted(time)
        case 1: return "yarın " + end.formatted(time)
        default:
            time = time.weekday(.wide)
            return end.formatted(time)
        }
    }
}
