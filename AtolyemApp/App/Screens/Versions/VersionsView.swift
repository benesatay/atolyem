import SwiftUI

struct VersionsView: View {
    @ObservedObject var viewModel: VersionsViewModel

    @ObservedObject var preparation: PreparationViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker("Görünüm", selection: $viewModel.layout) {
                    Text("Tarihe göre").tag(VersionsViewModel.Layout.date)
                    Text("Projeler").tag(VersionsViewModel.Layout.projects)
                    Text("İşler").tag(VersionsViewModel.Layout.jobs)
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
                if viewModel.layout != .jobs {
                    TextField("Model, sürüm veya filament ara", text: $viewModel.browser.query)
                        .textFieldStyle(.roundedBorder)
                    Picker("Sıralama", selection: $viewModel.browser.oldestFirst) {
                        Text("En yeni önce").tag(false)
                        Text("En eski önce").tag(true)
                    }.labelsHidden().fixedSize()
                }
                Spacer(minLength: 0)
                Button { viewModel.importFile() } label: { Label("Dosya ekle", systemImage: "plus") }
            }
            Divider()
            if viewModel.layout == .jobs {
                ScrollView { jobs }
            } else {
                browser
            }
        }
        .tint(.blue)
        .confirmationDialog("Sürüm silinsin mi?", isPresented: Binding(get: { viewModel.deleting != nil }, set: { if !$0 { viewModel.cancelDeletion() } }),
                            presenting: viewModel.deleting) { row in
            Button("Sürümü sil", role: .destructive) { Task { await viewModel.confirmDeletion(row) } }
            Button("Vazgeç", role: .cancel) { viewModel.cancelDeletion() }
        } message: { row in
            Text("\(row.projectName) · \(row.version.label) hiç basılmadı. Dosyaları ve hazırlık kaydı silinir; geri alınamaz.")
        }
        .confirmationDialog("Proje silinsin mi?", isPresented: Binding(get: { viewModel.deletingProject != nil }, set: { if !$0 { viewModel.cancelProjectDeletion() } }),
                            presenting: viewModel.deletingProject) { project in
            Button("Projeyi sil", role: .destructive) { Task { await viewModel.confirmDeletion(project) } }
            Button("Vazgeç", role: .cancel) { viewModel.cancelProjectDeletion() }
        } message: { project in
            Text("\(project.name) projesinin sürümü yok. Proje klasörü ve kaydı silinir; geri alınamaz.")
        }
    }

    @ViewBuilder private var browser: some View {
        let results = viewModel.matches
        if let selected = viewModel.selection(in: results) {
            HStack(alignment: .top, spacing: 14) {
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 5) {
                            Text("\(results.count) sürüm").font(.caption).foregroundStyle(.secondary)
                            if viewModel.layout == .projects {
                                ForEach(viewModel.projects(in: results), id: \.first?.version.project) { group in
                                    if let first = group.first {
                                        Text("\(first.projectName) · \(group.count)").font(.headline).padding(.top, 10)
                                        entries(group, selected: selected)
                                    }
                                }
                            } else {
                                entries(results, selected: selected)
                            }
                        }.padding(.horizontal, 6)
                    }
                    .onChange(of: results.map(\.id)) { _, _ in reader.scrollTo(selected.id) }
                    .onChange(of: viewModel.layout) { _, _ in reader.scrollTo(selected.id) }
                }.frame(minWidth: 220, idealWidth: 305, maxWidth: 355)
                Divider()
                ScrollView {
                    VersionInspection(row: selected, siblings: viewModel.siblings(of: selected), preparation: preparation)
                        .padding(.trailing, 8)
                }.id(ObjectIdentifier(selected)).frame(maxWidth: .infinity)
            }
        } else if viewModel.rows.isEmpty {
            ScrollView { jobs }
        } else {
            ContentUnavailableView.search(text: viewModel.browser.query)
        }
    }

    private func entries(_ rows: [VersionRowViewModel], selected: VersionRowViewModel) -> some View {
        ForEach(rows) { row in
            Button { viewModel.select(row) } label: {
                VersionEntry(row: row)
            }
            .buttonStyle(.plain)
            .background(selected.id == row.id ? Color.blue.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 10))
            .accessibilityAddTraits(selected.id == row.id ? .isSelected : [])
            .id(row.id)
        }
    }

    private var jobs: some View {
        VStack(alignment: .leading, spacing: 16) {
            if viewModel.sections.isEmpty {
                ContentUnavailableView("Henüz sürüm yok", systemImage: "shippingbox", description: Text("İlk baskın bitince burada görünür."))
            } else {
                ForEach(viewModel.sections) { section in
                    VStack(alignment: .leading, spacing: 8) {
                        if let header = section.header {
                            BuildRowView(viewModel: header)
                                .accessibilityElement(children: .contain)
                                .accessibilityAddTraits(.isHeader)
                        } else if !viewModel.hasLooseVersionsOnly {
                            SectionTitle("İşe bağlı olmayan sürümler")
                        }
                        CardList(data: section.rows) { row in VersionRowView(viewModel: row) }
                    }
                }
            }
            if !viewModel.emptyProjects.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle("Sürümü olmayan projeler")
                    CardList(data: viewModel.emptyProjects) { project in
                        HStack {
                            Text(project.name)
                            Spacer()
                            Button("Sil", role: .destructive) { viewModel.requestDeletion(of: project) }
                                .accessibilityLabel("\(project.name) projesini sil")
                        }
                        .padding(.horizontal, 16).padding(.vertical, 10)
                    }
                }
            }
            if !viewModel.cleanups.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(CleanupText.sectionTitle)
                    CardList(data: viewModel.cleanups) { cleanup in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(viewModel.cleanupTitle(cleanup))
                                Text(viewModel.cleanupDetail(cleanup)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Geri al") { Task { await viewModel.undo(cleanup) } }
                                .accessibilityLabel("Temizliği geri al: \(viewModel.cleanupTitle(cleanup))")
                        }
                        .padding(.horizontal, 16).padding(.vertical, 10)
                    }
                }
            }
        }
    }
}

private struct VersionEntry: View {
    @ObservedObject var row: VersionRowViewModel

    var body: some View {
        HStack {
            VersionThumbnail(source: row.preview.map { .image($0) } ?? row.cover.map { .url($0) }, size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(row.projectName).fontWeight(.semibold).lineLimit(2)
                HStack(spacing: 4) {
                    Text(VersionBrowser.badge(row.version)).foregroundStyle(.blue).bold()
                    Text(VersionBrowser.subtitle(row.version)).lineLimit(1)
                }.font(.callout)
                Text(ArchiveDate.dateTime(row.version.created)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if row.isFinal { Image(systemName: "checkmark.seal.fill").accessibilityLabel("Nihai") }
        }
        .padding(9).contentShape(Rectangle())
        .task(id: ObjectIdentifier(row)) { await row.loadPreview() }
    }
}
