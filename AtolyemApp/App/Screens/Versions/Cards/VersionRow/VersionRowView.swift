import SwiftUI

struct VersionRowView: View {
    @ObservedObject var viewModel: VersionRowViewModel

    var body: some View {
        HStack(spacing: 14) {
            Button { viewModel.showPlates() } label: {
                VersionThumbnail(source: viewModel.preview.map { .image($0) } ?? viewModel.cover.map { .url($0) }, size: 64)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Modeli göster")
            .help("Modeli ve plakaları göster")
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(viewModel.projectName).font(.body.weight(.medium)).lineLimit(1)
                    if viewModel.isFinal { StatusBadge(label: StateLabel(text: "Nihai", tone: .positive)) }
                    if viewModel.isKept { StatusBadge(label: StateLabel(text: "Saklanıyor", tone: .neutral)) }
                }
                if let verification = viewModel.verification {
                    Text(verification).font(.caption).textSelection(.enabled)
                }
                Text(viewModel.detail).font(.callout).foregroundStyle(.secondary)
                if let note = viewModel.note {
                    Text(note).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                }
            }
            Spacer(minLength: 12)
            Button("Yazdır") { Task { await viewModel.print() } }
                .disabled(!viewModel.canPrint)
                .help(viewModel.printHelp)
            Menu {
                Button("Modeli ve plakaları göster") { viewModel.showPlates() }
                Button("Bambu Studio’da aç") { Task { await viewModel.openInStudio() } }
                Button("Yazıcıdaki dosyayı doğrula") { Task { await viewModel.verifyStoredFile() } }
                Button("Finder’da göster") { Task { await viewModel.reveal() } }
                if viewModel.sourceURL != nil {
                    Button("MakerWorld sayfası") { viewModel.openSource() }
                }
                if viewModel.buildID != nil {
                    Button("İşi aç") { viewModel.openBuild() }
                }
                Button(viewModel.isKept ? "Saklamayı bırak" : "Sakla") { Task { await viewModel.setKept(!viewModel.isKept) } }
                    .help("Saklanan sürüm, daha yeni bir baskı bitse de silinmez")
                if viewModel.canMarkFinal {
                    Button("Nihai sürüm yap") { Task { await viewModel.markFinal() } }
                }
                if viewModel.canDelete {
                    Divider()
                    Button("Sürümü sil…", role: .destructive) { viewModel.requestDelete() }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Diğer işlemler")
        }
        .task(id: viewModel.id) { await viewModel.loadPreview() }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
