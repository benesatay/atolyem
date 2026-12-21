import SwiftUI

/// Genel bakıştaki "Değerlendirme bekliyor" satırı; `JobRowViewModel`'in kısa görünümü.
struct PendingReviewRow: View {
    @ObservedObject var viewModel: JobRowViewModel

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.title).font(.body.weight(.medium))
                Text(viewModel.stateText).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Beğendin mi?") { viewModel.review() }.buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
