import Foundation
import Darwin
import Security
import AtolyemKit

/// `Atolyem --agent-bridge`: ajanın (Claude Code, Codex) başlattığı stdio MCP sunucusu. Arşive ve yazıcıya dokunmaz; araç
/// çağrısını açık uygulamanın soketine iletir. Uygulama arayüzü bu kipte hiç kurulmaz.
enum AgentBridge {
    static let argument = "--agent-bridge"
    static let resumeArgument = "--resume-initialized"

    static func run() {
        // Sonraki isteğin baytları eski sürecin tamponunda kalırsa execv sırasında kaybolur.
        guard setvbuf(stdin, nil, _IONBF, 0) == 0, let installation = BridgeInstallation() else { return }
        var initialized = CommandLine.arguments.dropFirst(2).first == resumeArgument
        if initialized {
            write(["jsonrpc": "2.0", "method": "notifications/tools/list_changed"])
        }
        while true {
            var input = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
            let ready = poll(&input, 1, initialized ? 2000 : -1)
            if ready < 0 {
                if errno == EINTR { continue }
                return
            }
            let current = installation.useCurrentVersion(initialized: initialized)
            if ready == 0 { continue }
            guard input.revents & Int16(POLLIN | POLLHUP) != 0 else { return }
            guard let line = readLine(strippingNewline: true) else { return }
            guard let data = line.data(using: .utf8),
                  let message = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }
            if message["method"] as? String == "notifications/initialized", message["id"] == nil {
                initialized = true
            }
            let reply = current ? AgentMCP.respond(to: message, call: { forward($0, $1) })
                : message["id"].map { AgentMCP.error($0, -32603, "Güncel Atölyem köprüsü doğrulanamadı veya başlatılamadı.") }
            if let reply { write(reply) }
        }
    }

    private static func write(_ message: [String: Any]) {
        guard let output = try? JSONSerialization.data(withJSONObject: message) else { return }
        FileHandle.standardOutput.write(output + Data([10]))
    }

    static func forward(_ name: String, _ arguments: [String: Any], path: String = AgentSocket.path) -> AgentReply {
        do {
            let request = try JSONSerialization.data(withJSONObject: ["name": name, "arguments": arguments] as [String: Any])
            return try JSONDecoder().decode(AgentReply.self, from: AgentSocket.call(request, path: path))
        } catch {
            return .failure(ArchiveError.describe(error))
        }
    }
}

private struct BridgeInstallation {
    private let path: String
    private let original: FileIdentity
    private let requirement: SecRequirement

    private struct FileIdentity: Equatable {
        let device: dev_t
        let inode: ino_t

        init?(_ path: String) {
            var info = stat()
            guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return nil }
            device = info.st_dev
            inode = info.st_ino
        }
    }

    init?() {
        var own: SecCode?, code: SecStaticCode?, rule: SecRequirement?
        guard let path = Bundle.main.executablePath, let original = FileIdentity(path),
              SecCodeCopySelf([], &own) == errSecSuccess, let own,
              SecCodeCopyStaticCode(own, [], &code) == errSecSuccess, let code,
              SecCodeCopyDesignatedRequirement(code, [], &rule) == errSecSuccess, let rule else { return nil }
        self.path = path
        self.original = original
        requirement = rule
    }

    func useCurrentVersion(initialized: Bool) -> Bool {
        guard let installed = FileIdentity(path) else { return false }
        if installed == original { return true }
        var code: SecStaticCode?
        let url = URL(fileURLWithPath: path)
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code,
              SecStaticCodeCheckValidity(code, [], requirement) == errSecSuccess,
              FileIdentity(path) == installed else { return false }
        // Aynı stdin ve stdout ile devam eder. Okunmuş bir araç çağrısını tekrar göndermeyiz.
        let arguments = [path, AgentBridge.argument] + (initialized ? [AgentBridge.resumeArgument] : [])
        let argv = arguments.map { strdup($0) }
        defer { argv.forEach { free($0) } }
        execv(path, argv + [nil])
        return false
    }
}
