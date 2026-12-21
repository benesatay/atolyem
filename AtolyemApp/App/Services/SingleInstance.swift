import AppKit

/// Aynı Mac'te Atölyem'in tek kopyası çalışır; yoksa kayıt dosyasına, arşive ve yazıcıya iki kopya birden yazar.
enum SingleInstance {
    struct Instance: Equatable {
        let pid: pid_t
        let bundleID: String?
    }

    static func other(in running: [Instance], bundleID: String?, current: pid_t) -> Instance? {
        guard let bundleID else { return nil }
        return running.first { $0.bundleID == bundleID && $0.pid != current }
    }

    /// Testlerin host uygulaması kurulu paketle yan yana açılır; arşivi ve kayıtları ayrı olduğundan devam eder.
    @MainActor static func handOffIfRunning() {
        guard NSClassFromString("XCTestCase") == nil else { return }
        let bundleID = Bundle.main.bundleIdentifier
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID ?? "").filter { !$0.isTerminated }
        let instances = running.map { Instance(pid: $0.processIdentifier, bundleID: $0.bundleIdentifier) }
        guard let other = other(in: instances, bundleID: bundleID, current: ProcessInfo.processInfo.processIdentifier) else { return }
        running.first { $0.processIdentifier == other.pid }?.activate()
        exit(0)
    }
}
