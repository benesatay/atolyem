import SwiftUI

/// Yazıcının iş başında bildirdiği dış makara; bildirmediyse bunu söyler.
struct ReportedSpoolRow: View {
    let name: String?
    let hex: String?

    var body: some View {
        HStack {
            if let color = hex.flatMap({ Color(filamentHex: $0) }) {
                Circle().fill(color).overlay(Circle().strokeBorder(.secondary.opacity(0.4))).frame(width: 12, height: 12).accessibilityHidden(true)
            }
            Text(name.map { "Yazıcının bildirdiği: \($0)" } ?? "Yazıcı bu baskının makarasını bildirmedi.")
                .foregroundStyle(name == nil ? .secondary : .primary)
        }
        .accessibilityElement(children: .combine)
    }
}
