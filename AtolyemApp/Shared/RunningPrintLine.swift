import SwiftUI

/// Süren baskının bir filament satırı: renk noktası ve etiket.
struct RunningPrintLine: View {
    let line: RunningPrint.Line

    var body: some View {
        HStack(spacing: 6) {
            if let color = line.hex.flatMap({ Color(filamentHex: $0) }) {
                Circle().fill(color).overlay(Circle().strokeBorder(.secondary.opacity(0.4))).frame(width: 12, height: 12)
                    .accessibilityHidden(true)
            }
            Text(line.label)
        }
    }
}
