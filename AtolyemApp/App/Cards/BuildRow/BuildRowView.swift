import SwiftUI

struct BuildRowView: View {
    @ObservedObject var viewModel: BuildRowViewModel

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(viewModel.title).font(.body.weight(.medium)).lineLimit(1)
                Text(viewModel.subtitle).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 12)
            if viewModel.awaitsReview {
                Button("Beğendin mi?") { viewModel.open() }.buttonStyle(.borderedProminent)
            } else {
                StatusBadge(label: viewModel.badge)
                Button("Aç") { viewModel.open() }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
