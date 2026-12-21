import SwiftUI

/// Plaka kartları yan yana; `selected` verilirse o plaka `selectionLabel` ile vurgulanır ve karta dokunmak plakayı seçer.
struct PlateGalleryView: View {
    @ObservedObject var viewModel: PlateGalleryViewModel
    var selected: Int?
    var selectionLabel = "Gönderilecek"
    var selectionHint = "Gönderilecek plaka olarak seçer"
    var imageSize: CGFloat = 150
    var onSelect: ((Int) -> Void)?

    var body: some View {
        Group {
            switch viewModel.state {
            case .loading:
                ProgressView("Plakalar okunuyor…").controlSize(.small).frame(maxWidth: .infinity, minHeight: imageSize)
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            case .loaded(let plates):
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(plates) { plate in card(plate) }
                    }
                    .padding(2)
                }
            }
        }
        .task(id: viewModel.id) { await viewModel.load() }
    }

    @ViewBuilder private func card(_ plate: PlateGalleryViewModel.Plate) -> some View {
        let isSelected = plate.number == selected
        let content = VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                AppImage(source: plate.image.map { .image($0) }, placeholder: .system("square.dashed"))
                    .frame(width: imageSize, height: imageSize)
                    // Studio'nun plaka görüntüsü saydam zeminli; koyu modeller karanlık temada da görünür kalmalı.
                    .background(Color.white.opacity(0.9), in: RoundedRectangle(cornerRadius: CornerRadius.image, style: .continuous))
                    .accessibilityHidden(true)
                if isSelected {
                    Text(selectionLabel).font(.caption2.weight(.semibold)).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.accentColor, in: Capsule()).foregroundStyle(.white).padding(6)
                }
            }
            Text(plate.title).font(.callout.weight(.medium)).lineLimit(1)
            Text(plate.detail).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            ForEach(plate.filaments, id: \.self) { filament in
                HStack(spacing: 5) {
                    Circle().fill(filament.hex.flatMap { Color(filamentHex: $0) } ?? .secondary.opacity(0.3))
                        .overlay(Circle().strokeBorder(Color.primary.opacity(0.2)))
                        .frame(width: 10, height: 10)
                        .accessibilityHidden(true)
                    Text(filament.label).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
        .frame(width: imageSize)
        .padding(8)
        .background(isSelected ? Color.selectedRow : Color.clear, in: RoundedRectangle(cornerRadius: CornerRadius.tile, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: CornerRadius.tile, style: .continuous).strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: isSelected ? 2 : 1))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])

        if let onSelect {
            Button { onSelect(plate.number) } label: { content.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityLabel("\(plate.title), \(plate.detail)")
                .accessibilityHint(selectionHint)
        } else {
            content
        }
    }
}
