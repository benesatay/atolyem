import SwiftUI

/// Plakanın 3B modeli, Studio'nun Hazırla görünümü gibi: parçalar filament rengiyle tablanın üstünde; döndürülür, yaklaşılır, kaydırılır.
struct ModelPreviewView: View {
    @ObservedObject var viewModel: ModelPreviewViewModel
    var height: CGFloat = 420

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                ModelMetalView(scene: viewModel.scene)
                    .accessibilityLabel(viewModel.accessibilityLabel)
                switch viewModel.state {
                case .loading:
                    ProgressView("Model okunuyor…").padding(12).background(.regularMaterial, in: RoundedRectangle(cornerRadius: CornerRadius.tile))
                case .failed(let message):
                    Label(message, systemImage: "exclamationmark.triangle").padding(12).background(.regularMaterial, in: RoundedRectangle(cornerRadius: CornerRadius.tile))
                case .idle, .loaded:
                    if let message = viewModel.message {
                        Text(message).padding(12).background(.regularMaterial, in: RoundedRectangle(cornerRadius: CornerRadius.tile))
                    }
                }
            }
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: CornerRadius.tile, style: .continuous))
            if let dimensions = viewModel.scene?.dimensionText {
                Text(dimensions)
                    .font(.callout.weight(.medium).monospacedDigit())
                    .textSelection(.enabled)
            }
            Text("Sürükle: döndür · ⌥ ya da sağ tuşla sürükle: kaydır · kaydır/kıstır: yakınlaş").font(.caption2).foregroundStyle(.secondary)
        }
        .task(id: viewModel.id) { await viewModel.load() }
    }
}
