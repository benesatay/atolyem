import SwiftUI

struct RecommendationsView: View {
    @ObservedObject var viewModel: RecommendationsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Card(padding: 20) {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Bugün ne basalım?").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                        Text("Koleksiyonundan 3 saatin altında bir aday ve bir alternatif.").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(viewModel.loadTitle) { Task { await viewModel.load() } }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                }
            }
            if !viewModel.rows.isEmpty {
                CardGrid(data: viewModel.rows) { row in ModelCardView(viewModel: row) }
            }
        }
    }
}
