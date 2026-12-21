import SwiftUI
import AtolyemKit

struct ModelDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: ModelDetailViewModel
    @StateObject private var page = MakerWorldPageState()
    @ViewState private var showDetails = false

    init(item: CatalogModel, app: AppModel, coordinator: any Coordinator<AppRoute>) {
        _model = StateObject(wrappedValue: ModelDetailViewModel(item: item, app: app, coordinator: coordinator))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.item.name).font(.title2.weight(.semibold)).lineLimit(1).accessibilityAddTraits(.isHeader)
                    Text(model.detail)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if page.loading { ProgressView().controlSize(.small).accessibilityLabel("Sayfa yükleniyor") }
                Button { page.reload += 1 } label: { Image(systemName: "arrow.clockwise") }
                    .help("Yenile").accessibilityLabel("Sayfayı yenile")
                Button { model.copyLink() } label: { Image(systemName: "link") }
                    .help("Bağlantıyı kopyala").accessibilityLabel("Bağlantıyı kopyala")
                Button { model.openInBrowser() } label: { Image(systemName: "safari") }
                    .help("Tarayıcıda aç").accessibilityLabel("Tarayıcıda aç")
                Button("Kapat") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            if let error = page.failure { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout) }
            if let url = model.sourceURL {
                MakerWorldPreview(url: url, state: page,
                                  onOpenInStudio: { link in Task { await model.openInStudio(link) } },
                                  onSignInNeeded: { model.signInNeeded(page: $0) })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
                    .accessibilityLabel("MakerWorld model sayfası")
            }
            if !model.description.isEmpty || !model.profiles.isEmpty {
                DisclosureGroup("Açıklama ve profiller", isExpanded: $showDetails) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            if !model.description.isEmpty { Text(model.description).textSelection(.enabled) }
                            ForEach(Array(model.profiles.enumerated()), id: \.offset) { _, label in Text(label).font(.callout) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                    }
                    .frame(maxHeight: 140)
                }
            }
            HStack {
                Label("Basmak için sayfadaki “Open in Bambu Studio”ya bas.", systemImage: "hand.point.up.left")
                    .font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("İlgimi çekmedi") { Task { if await model.reject() { dismiss() } } }
            }
        }
        .padding(22)
        .frame(width: 960, height: 740)
        .task { model.load() }
    }
}

