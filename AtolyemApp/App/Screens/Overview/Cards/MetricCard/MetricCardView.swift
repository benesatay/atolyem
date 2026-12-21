import SwiftUI

struct MetricCardView: View {
    @ObservedObject var viewModel: MetricCardViewModel

    var body: some View {
        Button { viewModel.open() } label: {
            Card {
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: viewModel.icon).foregroundStyle(.green).accessibilityHidden(true)
                    Text("\(viewModel.value)").font(.system(size: 26, weight: .semibold, design: .rounded)).monospacedDigit()
                    Text(viewModel.title).font(.callout).foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(viewModel.hint)
    }
}
