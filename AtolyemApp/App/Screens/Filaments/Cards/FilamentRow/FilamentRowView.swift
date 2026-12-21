import SwiftUI

struct FilamentRowView: View {
    @ObservedObject var viewModel: FilamentRowViewModel

    var body: some View {
        HStack(spacing: 12) {
            FilamentSwatch(hex: viewModel.hex, style: viewModel.filament.color_style)
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.title).font(.body.weight(.medium))
                Text(viewModel.detail).font(.callout).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            Button { viewModel.edit() } label: { Image(systemName: "pencil") }
                .buttonStyle(.borderless)
                .help("Filamenti düzenle")
                .accessibilityLabel("Düzenle")
            Button { viewModel.delete() } label: { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .help("Filamenti sil")
                .accessibilityLabel("Sil")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
