import SwiftUI

struct ContentView: View {
    @ObservedObject var router: AppRouter
    @ObservedObject var viewModel: ContentViewModel

    var body: some View {
        Group {
            if viewModel.needsArchive { ArchiveSetupView(viewModel: viewModel.settings) } else { window }
        }
        .tint(.green)
        .sheet(item: Binding(get: { router.sheet }, set: { if $0 == nil { viewModel.dismissSheet() } }), onDismiss: { router.presentNextSheet() }) { sheet in
            Group {
                switch sheet {
                case .newSpool(let template): FilamentFormView(app: viewModel.app, editor: viewModel.filaments, filament: nil, template: template)
                case .importVersion: ImportVersionView(app: viewModel.app)
                case .filamentCheck(let job): FilamentCheckView(job: job, app: viewModel.app)
                case .review(let job): ReviewView(job: job, app: viewModel.app)
                case .build(let id): BuildView(buildID: id, app: viewModel.app, control: viewModel.control)
                case .modelDetail(let item): ModelDetailView(item: item, app: viewModel.app, coordinator: router)
                case .filament(let filament): FilamentFormView(app: viewModel.app, editor: viewModel.filaments, filament: filament)
                case .sendToPrinter(let request):
                    SendToPrinterView(control: viewModel.control, request: request, projectName: viewModel.app.projectName(request.version.project))
                case .plates(let version): PlatesView(version: version, app: viewModel.app)
                }
            // Karar gerekçesi: docs/memory-bank/filament-feedback.md (D-02).
            }.id(sheet.id)
        }
        .alert("İşlem tamamlanamadı", isPresented: Binding(get: { viewModel.error != nil }, set: { if !$0 { viewModel.dismissError() } })) {
            if viewModel.hasErrorSettings {
                Button("Yerel Ağ ayarını aç") { viewModel.openErrorSettings() }
            }
            Button("Tamam", role: .cancel) { viewModel.dismissError() }
        } message: {
            Text(viewModel.error ?? "")
        }
    }

    private var window: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            Group {
                if router.tab == .versions {
                    VStack(alignment: .leading, spacing: 14) {
                        header
                        content
                    }
                    .padding(18)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            header
                            content
                        }
                        .padding(.horizontal, 32)
                        .padding(.vertical, 28)
                        .frame(maxWidth: 880, alignment: .leading)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .background(Color(nsColor: .windowBackgroundColor))
            .overlay(alignment: .bottom) {
                if let toast = viewModel.toast { ToastView(toast: toast).padding(.bottom, 24).transition(.move(edge: .bottom).combined(with: .opacity)) }
            }
            .animation(.easeOut(duration: 0.2), value: viewModel.toast)
            .onChange(of: viewModel.toast) { _, toast in
                guard let toast else { return }
                NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                     userInfo: [.announcement: toast.text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
            }
        }
    }

    private var sidebar: some View {
        List(selection: Binding(get: { router.tab }, set: { if let tab = $0 { viewModel.select(tab) } })) {
            ForEach(AppTab.sidebarGroups, id: \.title) { group in
                Section(group.title) {
                    ForEach(group.tabs) { tab in
                        Label(tab.title, systemImage: tab.systemImage).tag(tab)
                    }
                }
            }
        }
        .safeAreaInset(edge: .top) {
            HStack(spacing: 10) {
                BrandMark(size: 30)
                Text("Atölyem").font(.title3.weight(.semibold))
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
        }
        .safeAreaInset(edge: .bottom) { PrinterStatusView(viewModel: viewModel.status).padding(12) }
        .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 260)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(router.tab.title).font(.largeTitle.weight(.bold)).accessibilityAddTraits(.isHeader)
                if let subtitle = viewModel.subtitle(for: router.tab) { Text(subtitle).foregroundStyle(.secondary) }
            }
            Spacer()
            if viewModel.isBusy { ProgressView().controlSize(.small).accessibilityLabel("İşlem sürüyor") }
            if !viewModel.isBooted { Button("Yeniden dene") { Task { await viewModel.reload() } } }
        }
    }

    @ViewBuilder private var content: some View {
        switch router.tab {
        case .preparation: PreparationView(viewModel: viewModel.preparation)
        case .overview: OverviewView(viewModel: viewModel.overview)
        case .library: LibraryView(viewModel: viewModel.library)
        case .recommendations: RecommendationsView(viewModel: viewModel.recommendations)
        case .versions: VersionsView(viewModel: viewModel.versions, preparation: viewModel.preparation)
        case .jobs: JobsView(viewModel: viewModel.jobs)
        case .filaments: FilamentsView(viewModel: viewModel.filaments)
        case .connection: ConnectionView(viewModel: viewModel.connection)
        case .settings: SettingsView(viewModel: viewModel.settings)
        }
    }
}

/// Ekranı kapatmayan geri bildirim; dokunuşları alttaki içeriğe bırakır.
private struct ToastView: View {
    let toast: Feedback.Toast

    var body: some View {
        Label(toast.text, systemImage: toast.isInfo ? "info.circle.fill" : "checkmark.circle.fill")
            .font(.callout.weight(.medium))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().stroke(.quaternary))
            .floatingShadow()
            .allowsHitTesting(false)
    }
}
