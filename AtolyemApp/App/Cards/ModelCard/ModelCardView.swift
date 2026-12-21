import SwiftUI

struct ModelCardView: View {
    @ObservedObject var viewModel: ModelCardViewModel

    var body: some View {
        Button {
            viewModel.select()
        } label: {
            Card(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Color.green.opacity(0.12)
                        .aspectRatio(4 / 3, contentMode: .fit)
                        .overlay {
                            AppImage(source: viewModel.cover.map { .url($0) }, placeholder: .system("cube"))
                                .font(.largeTitle)
                                .foregroundStyle(.green)
                        }
                        .clipped()
                        .overlay(alignment: .topLeading) {
                            if let badge = viewModel.badge { StatusBadge(label: StateLabel(text: badge, tone: .positive)).padding(10) }
                        }
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(viewModel.name).font(.body.weight(.medium)).lineLimit(2, reservesSpace: true)
                        Text(viewModel.detail).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                        Text(viewModel.categories).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                    }
                    .padding(12)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel([viewModel.name, viewModel.badge, viewModel.detail].compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint("Model sayfasını açar")
        .task(id: viewModel.id) { await viewModel.load() }
    }
}
