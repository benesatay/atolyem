import Foundation

/// Aynı ikili iki kipte çalışır: argümansız uygulama, `--agent-bridge` ile ajan köprüsü.
@main enum AtolyemMain {
    @MainActor static func main() {
        if CommandLine.arguments.dropFirst().first == AgentBridge.argument {
            AgentBridge.run()
        } else {
            AtolyemApp.main()
        }
    }
}
