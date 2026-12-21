import SwiftUI

struct LibraryView: View {
    @ObservedObject var viewModel: LibraryViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                searchField
                Button { Task { await viewModel.update() } } label: {
                    if viewModel.isUpdating { ProgressView().controlSize(.small).accessibilityLabel("Koleksiyonlar güncelleniyor") } else { Text("Güncelle") }
                }
                .disabled(viewModel.isUpdating || viewModel.awaitsExport)
                .help("MakerWorld koleksiyonlarını yeniden çeker")
            }
            if viewModel.awaitsExport { ExportSteps(viewModel: viewModel) }
            if viewModel.sections.isEmpty {
                if viewModel.search.isEmpty {
                    ContentUnavailableView("Koleksiyon boş", systemImage: "square.stack.3d.up")
                } else {
                    ContentUnavailableView.search(text: viewModel.search)
                }
            } else {
                LazyVStack(alignment: .leading, spacing: 28) {
                    ForEach(viewModel.sections) { section in
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                SectionTitle(section.name)
                                Text(section.countText).font(.callout).foregroundStyle(.tertiary)
                            }
                            CardGrid(data: section.cards) { card in ModelCardView(viewModel: card) }
                        }
                    }
                }
            }
        }
        .task(id: viewModel.search) {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            viewModel.load()
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("Model, tasarımcı ya da koleksiyon ara", text: $viewModel.search)
                .textFieldStyle(.plain)
            if !viewModel.search.isEmpty {
                Button { viewModel.clearSearch() } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Aramayı temizle")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
    }
}

/// Dışa aktarımı bekleyen Güncelle'nin adımları; yer imi bir kez kurulur.
private struct ExportSteps: View {
    @ObservedObject var viewModel: LibraryViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("MakerWorld koleksiyonlarını aktar", systemImage: "arrow.down.circle").font(.headline).accessibilityAddTraits(.isHeader)
            Text("Tarayıcıda açılan koleksiyonlar sayfasında, MakerWorld'e giriş yapmışken \u{201C}Atölyem'e aktar\u{201D} yer imine bas. Dosya İndirilenler'e inince koleksiyonlar burada kendiliğinden güncellenir.")
            Text("Yer imi yoksa kodunu kopyala, tarayıcıda yeni bir yer imi oluştur ve adres alanına yapıştır.")
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Button("Yer imi kodunu kopyala") { viewModel.copyBookmarklet() }
                Button("Vazgeç") { viewModel.cancelUpdate() }
                Spacer()
                ProgressView().controlSize(.small).accessibilityLabel("Dışa aktarım bekleniyor")
            }
        }
        .font(.callout)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
        .accessibilityElement(children: .contain)
    }
}
