import SwiftUI

struct PrinterStatusView: View {
    @ObservedObject var viewModel: PrinterStatusViewModel

    var body: some View {
        Button { viewModel.open() } label: {
            HStack(spacing: 8) {
                Circle().fill(dotColor).frame(width: 8, height: 8).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Bambu Lab A1").font(.callout.weight(.medium))
                    Text(viewModel.detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(10)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Yazıcı ekranını açar")
    }

    private var dotColor: Color {
        switch viewModel.tone {
        case .live: .green
        case .waiting: .orange
        case .failed: .red
        case .idle: .secondary
        }
    }
}
