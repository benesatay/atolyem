import SwiftUI
import AppKit

// Use the property wrapper explicitly; the macOS 27 SDK also exports a State macro.
typealias ViewState<Value> = SwiftUI.State<Value>

struct AtolyemApp: App {
    @StateObject private var app: AppModel
    @StateObject private var router: AppRouter
    @StateObject private var content: ContentViewModel

    init() {
        SingleInstance.handOffIfRunning()
        let feedback = Feedback()
        let records = AppModel.savedRoot().map { LocalRecordStore(url: LocalRecordStore.url(archive: $0)) }
        let app = AppModel(feedback: feedback, catalog: LocalCatalog(), data: RecordData(store: records, feedback: feedback, catalog: true))
        let router = AppRouter()
        app.coordinator = router
        _app = StateObject(wrappedValue: app)
        _router = StateObject(wrappedValue: router)
        _content = StateObject(wrappedValue: ContentViewModel(app: app, coordinator: router))
    }

    var body: some Scene {
        WindowGroup {
            ContentView(router: router, viewModel: content)
                .frame(minWidth: 900, minHeight: 650)
                .task {
                    BrandAssets.applyApplicationIcon()
                    QuitRequestHandler.install(isWorking: { content.isWorking }, closeSheets: { router.closeAll() })
                    await app.start()
                    // Testlerin host uygulaması gerçek UserDefaults'u okur; açık uygulamanın soketini ezmemeli.
                    if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil { content.agent.start() }
                    guard !TestHost.isActive else { return }
                    content.connection.connectSaved()
                    app.data.start()
                }
        }
        .defaultSize(width: 1180, height: 790)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}
