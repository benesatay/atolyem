import SwiftUI

struct StatusBadge: View {
    let label: StateLabel

    var body: some View {
        Text(label.text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(label.tone.color)
            .background(label.tone.color.opacity(0.14), in: Capsule())
    }
}

extension StateLabel.Tone {
    var color: Color {
        switch self {
        case .active: .blue
        case .positive: .green
        case .warning: .orange
        case .negative: .red
        case .neutral: .secondary
        }
    }
}
