import SwiftUI
import AtolyemKit

struct FilamentSwatch: View {
    let hex: String
    var style: FilamentColorStyle = .solid
    var body: some View {
        Group {
            if style == .multicolor {
                Circle().fill(AngularGradient(colors: [.pink, .orange, .yellow, .green, .blue, .purple, .pink], center: .center))
            } else if let color = Color(filamentHex: hex) {
                Circle().fill(color)
            } else {
                Circle().strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1, dash: [3]))
            }
        }
        .frame(width: 22, height: 22)
        .overlay(Circle().strokeBorder(.secondary.opacity(0.25)))
        .accessibilityHidden(true)
    }
}
