import Foundation

/// Arşivin Git deposuna salt okunur sorular. Kit süreç çalıştırmaz; saklama kuralının yayın denetimi bu yüzden uygulamadadır.
// İş kuralı: docs/memory-bank/print-builds.md (PB-12), kit reposunda.
struct ArchiveGit: Sendable {
    let root: String
    let executable: String
    let timeout: TimeInterval

    init(root: String, executable: String = "/usr/bin/git", timeout: TimeInterval = 60) {
        self.root = root
        self.executable = executable
        self.timeout = timeout
    }

    /// Klasörün bugünkü içeriği origin'deki dalda varsa `true`: commit'lenmiş, değişmemiş ve uzak dalın ucu yerelin bildiğiyle aynı.
    /// Ağ yoksa ya da dal origin'in gerisindeyse `false`; silme sonraki denemeye kalır.
    func isPublished(_ directory: String) -> Bool {
        guard let upstream = run("rev-parse", "--verify", "--quiet", "@{u}"), !upstream.isEmpty,
              let name = run("rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}"),
              let slash = name.firstIndex(of: "/"),
              let remote = run("ls-remote", "--heads", String(name[..<slash]), "refs/heads/" + name[name.index(after: slash)...]),
              remote.split(separator: "\t").first.map(String.init) == upstream,
              let listed = run("ls-tree", "-r", "--name-only", upstream, "--", directory), !listed.isEmpty,
              run("status", "--porcelain", "--untracked-files=all", "--", directory) == "",
              run("diff", "--quiet", upstream, "--", directory) != nil else { return false }
        return true
    }

    // Kilit dosyası açılmaz: aynı anda çalışan günlük yedeğin Git işlemiyle çakışmaz. Ağda takılan çağrı süre dolunca kesilir.
    private func run(_ arguments: String...) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["-C", root] + arguments
        process.environment = ProcessInfo.processInfo.environment.merging(["GIT_OPTIONAL_LOCKS": "0", "GIT_TERMINAL_PROMPT": "0"]) { $1 }
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try StudioProcessRun().run(process, timeout: timeout) } catch { return nil }
        return String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
