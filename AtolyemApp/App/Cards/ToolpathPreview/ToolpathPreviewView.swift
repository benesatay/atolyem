import SwiftUI
import AtolyemKit

/// Plakanın katman önizlemesi: 3B yollar, katman kaydırıcısı ve türlerin açıklaması. Destek ve brim burada görünür.
struct ToolpathPreviewView: View {
    @ObservedObject var viewModel: ToolpathPreviewViewModel
    var height: CGFloat = 420
    var scrollsPage = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                ToolpathMetalView(scene: viewModel.scene, topLayer: viewModel.topLayer, onlyTopLayer: viewModel.onlyTopLayer, hidden: viewModel.hidden,
                                  fitsDrawnLayers: viewModel.hasPrinterLayer, scrollsPage: scrollsPage)
                    .accessibilityLabel(viewModel.scene.map { "Plaka \($0.plate) katman önizlemesi, \(viewModel.layerLabel)" } ?? "Katman önizlemesi")
                switch viewModel.state {
                case .loading(let plate, let fraction):
                    ProgressView(value: fraction) { Text("Plaka \(plate) G-code'u okunuyor…") }
                        .frame(width: 260).padding(12).background(.regularMaterial, in: RoundedRectangle(cornerRadius: CornerRadius.tile))
                case .failed(let message):
                    Label(message, systemImage: "exclamationmark.triangle").padding(12).background(.regularMaterial, in: RoundedRectangle(cornerRadius: CornerRadius.tile))
                case .idle, .loaded:
                    EmptyView()
                }
            }
            .frame(height: height)
            .overlay(alignment: .bottomTrailing) {
                if viewModel.canReturnToLive {
                    Button("Canlıya dön", action: viewModel.returnToLive)
                        .buttonStyle(.borderedProminent)
                        .padding(10)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: CornerRadius.tile, style: .continuous))
            if viewModel.layerCount > 1 {
                HStack(spacing: 10) {
                    Slider(value: Binding(get: { Double(viewModel.topLayer) }, set: { viewModel.setTopLayer(Int($0.rounded())) }),
                           in: 0...Double(viewModel.layerCount - 1), step: 1) { Text("Katman") }
                        .labelsHidden()
                        .accessibilityValue(viewModel.layerLabel)
                    Stepper("Katman", value: Binding(get: { viewModel.topLayer }, set: { viewModel.setTopLayer($0) }), in: 0...(viewModel.layerCount - 1))
                        .labelsHidden()
                    Text(viewModel.layerLabel).font(.callout).monospacedDigit().frame(minWidth: 190, alignment: .leading)
                    Toggle("Yalnız bu katman", isOn: Binding(get: { viewModel.onlyTopLayer }, set: { viewModel.setOnlyTopLayer($0) }))
                }
            }
            if !viewModel.legend.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading, spacing: 6) {
                    ForEach(viewModel.legend) { item in
                        Button { viewModel.toggle(item.feature) } label: {
                            HStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: CornerRadius.swatch).fill(ToolpathPalette.color(item.feature)).frame(width: 12, height: 12)
                                    .opacity(item.isVisible ? 1 : 0.25).accessibilityHidden(true)
                                Text(item.name).font(.caption).foregroundStyle(item.isVisible ? .primary : .tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(item.isVisible ? "Görünüyor" : "Gizli")
                        .accessibilityHint("Bu türü önizlemede gösterir ya da gizler")
                    }
                }
                Text(scrollsPage
                     ? "Sürükle: döndür · Sağ tuşla sürükle: kaydır · ⌥ ile kaydır veya kıstır: yakınlaş"
                     : "Sürükle: döndür · ⌥ ya da sağ tuşla sürükle: kaydır · kaydır/kıstır: yakınlaş")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}
