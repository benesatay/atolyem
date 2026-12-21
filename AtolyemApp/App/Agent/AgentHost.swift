import Foundation
import AtolyemKit

/// Ajan soketini Ayarlar'daki anahtara göre açar ve kapatır. Anahtar kapalıyken soket dosyası da yoktur;
/// varsayılanı kapalıdır.
@MainActor final class AgentHost: ObservableObject {
    static let defaultsKey = "agentAccess"
    @Published private(set) var enabled: Bool
    private let defaults: UserDefaults
    private let feedback: Feedback
    private let path: String
    private let handler: @Sendable (Data) async -> Data
    typealias Prompt = @MainActor (String, String, Bool, ContinuousClock.Instant) async -> Bool
    private let prompt: Prompt
    private var session = UUID()
    private let access = AgentAccess()
    private let filamentEditor: AgentFilaments?
    private let archiveRoot: () -> String?
    private var started = false
    private var server: AgentSocketServer?

    init(defaults: UserDefaults, feedback: Feedback, path: String = AgentSocket.path,
         archiveRoot: @escaping () -> String? = { nil },
         filamentEditor: AgentFilaments? = nil,
         prompt: @escaping Prompt = AgentAccess.prompt, handler: @escaping @Sendable (Data) async -> Data) {
        self.archiveRoot = archiveRoot
        self.filamentEditor = filamentEditor
        self.prompt = prompt
        self.defaults = defaults; self.feedback = feedback; self.path = path; self.handler = handler
        enabled = defaults.bool(forKey: Self.defaultsKey)
    }

    var isListening: Bool { server != nil }

    /// Uygulama açılınca bir kez çağrılır; testlerin host uygulaması çağırmaz.
    func start() {
        started = true
        listen()
    }

    func stop() {
        started = false
        listen()
    }

    func setEnabled(_ enabled: Bool) {
        self.enabled = enabled
        defaults.set(enabled, forKey: Self.defaultsKey)
        listen()
    }

    private func respond(_ data: Data, session: UUID) async -> Data {
        let active = { self.session == session && self.started && self.enabled }
        let deadline = ContinuousClock.now.advanced(by: .seconds(60))
        var completed: AgentReply?
        let granted = await access.allow(data, archiveRoot: archiveRoot(), active: active, completeLimits: { arguments in
            completed = await filamentEditor?.completeMissingLimits(arguments) { active() && ContinuousClock.now < deadline }
            return completed.map { !$0.isError }
        }) { name, details, sensitive in
            await prompt(name, details, sensitive, deadline)
        }
        if let completed { return active() ? (try? JSONEncoder().encode(completed)) ?? Data() : Data() }
        guard granted, active(), ContinuousClock.now < deadline else {
            return (try? JSONEncoder().encode(AgentReply.failure("İzin verilmedi veya süre doldu."))) ?? Data()
        }
        let result = await handler(data)
        return active() ? result : Data()
    }

    private func listen() {
        guard started, enabled else {
            session = UUID()
            server?.stop()
            server = nil
            return
        }
        guard server == nil else { return }
        let current = session
        let server = AgentSocketServer(path: path) { [weak self] data in
            await self?.respond(data, session: current) ?? Data()
        }
        do {
            try server.start()
            self.server = server
        } catch {
            setEnabled(false)
            feedback.show(error: "Ajan erişimi açılamadı: " + ArchiveError.describe(error))
        }
    }
}
