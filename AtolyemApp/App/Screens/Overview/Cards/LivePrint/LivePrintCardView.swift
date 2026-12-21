import SwiftUI

/// Süren baskının plakası, Yazdır sayfasındaki katman önizlemesiyle; altında sürüm, filamentler, gram ve süre tahmini.
struct LivePrintCardView: View {
    @ObservedObject var viewModel: LivePrintCardViewModel

    var body: some View {
        if let preview = viewModel.preview {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(viewModel.title)
                Card(padding: 16) {
                    VStack(alignment: .leading, spacing: 14) {
                        ToolpathPreviewView(viewModel: preview, height: 320)
                        if let details = viewModel.details { info(details) }
                    }
                }
            }
        }
    }

    private func info(_ details: LivePrintCardViewModel.Details) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if !details.version.isEmpty {
                Text(details.version).font(.headline)
            }
            ForEach(details.filaments, id: \.self) { RunningPrintLine(line: $0) }
            ForEach([details.grams, details.duration].compactMap { $0 }, id: \.self) { line in
                Text(line).foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .monospacedDigit()
    }
}
