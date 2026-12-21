import SwiftUI

struct JobRowView: View {
    @ObservedObject var viewModel: JobRowViewModel

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(viewModel.title).font(.body.weight(.medium)).lineLimit(1)
                Text(viewModel.subtitle).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                if let note = viewModel.note {
                    Text(note).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                }
            }
            Spacer(minLength: 12)
            if viewModel.awaitsReview {
                Button("Beğendin mi?") { viewModel.review() }.buttonStyle(.borderedProminent)
            } else {
                StatusBadge(label: viewModel.badge)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
