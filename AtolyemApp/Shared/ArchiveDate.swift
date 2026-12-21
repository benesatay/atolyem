import Foundation

enum ArchiveDate {
    /// Arşiv tarihi ISO 8601 metnidir; okunamazsa olduğu gibi gösterilir.
    static func text(_ value: String) -> String {
        format(value, .dateTime.day().month(.abbreviated).year())
    }

    /// Tarih ve saat; aynı günde biten baskıları ayırmak için.
    static func dateTime(_ value: String) -> String {
        format(value, .dateTime.day().month(.abbreviated).year().hour().minute())
    }

    private static func format(_ value: String, _ style: Date.FormatStyle) -> String {
        guard let date = ISO8601DateFormatter().date(from: value) else { return value }
        return date.formatted(style.locale(Locale(identifier: "tr_TR")))
    }
}
