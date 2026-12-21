import SwiftUI

struct OverviewView: View {
    @ObservedObject var viewModel: OverviewViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            PrinterCardView(viewModel: viewModel.printer)
            CameraCardView(viewModel: viewModel.camera)
            LivePrintCardView(viewModel: viewModel.livePrint)
            if !viewModel.reviewBuilds.isEmpty || !viewModel.pendingReviews.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle("Değerlendirme bekleyen işler")
                    if !viewModel.reviewBuilds.isEmpty { CardList(data: viewModel.reviewBuilds) { row in BuildRowView(viewModel: row) } }
                    if !viewModel.pendingReviews.isEmpty { CardList(data: viewModel.pendingReviews) { row in PendingReviewRow(viewModel: row) } }
                }
            }
            HStack(spacing: 12) {
                ForEach(viewModel.metrics) { metric in MetricCardView(viewModel: metric) }
            }
            builds("Devam eden işler", viewModel.ongoingBuilds)
            builds("Tamamlanan işler", viewModel.completedBuilds)
            Label("Atölyem açıkken bastıkların kendiliğinden arşivlenir.", systemImage: "arrow.down.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func builds(_ title: String, _ rows: [BuildRowViewModel]) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title)
                CardList(data: rows) { row in BuildRowView(viewModel: row) }
            }
        }
    }
}
