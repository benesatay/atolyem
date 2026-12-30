import AppKit
import AtolyemKit

/// Mac'in coordinator'ı: seçili sekmeyi ve açık sheet'i taşır, bağlantıları varsayılan uygulamada açar.
@MainActor final class AppRouter: ObservableObject, Coordinator {
    @Published private(set) var tab: AppTab = .overview
    @Published private(set) var sheet: AppSheet?

    private var pendingFilamentJobs: [String: PrintJob] = [:]
    private var pendingSheets: [AppSheet] = []

    var isPresenting: Bool { sheet != nil }

    func isPresenting(_ route: AppRoute) -> Bool {
        guard case .sheet(let expected) = route else { return false }
        return sheet == expected
    }

    // İş kuralı: docs/memory-bank/filament-feedback.md (FB-02, FB-03).
    func show(_ route: AppRoute) {
        switch route {
        case .pendingFilamentChecks(let jobs, let restore):
            pendingFilamentJobs = Dictionary(uniqueKeysWithValues: jobs.map { ($0.id, $0) })
            pendingSheets.removeAll { screen in
                if case .filamentCheck(let job) = screen { return pendingFilamentJobs[job.id] == nil }
                return false
            }
            if restore, let latest = jobs.first { enqueueFilamentCheck(latest); presentNextSheet() }
        case .printFinished(let job, let build):
            let review: [AppSheet] = build.map { [.build($0)] } ?? (job.awaitsReview ? [.review(job)] : [])
            // Gram düşümü kontrolü kapattıysa sorulmaz; yalnız makara bilinmiyor ya da az kaldıysa açılır (FB-04).
            let screens = review + (job.awaitsFilamentCheck ? [.filamentCheck(job)] : [])
            for screen in screens where screen != sheet && !pendingSheets.contains(screen) { pendingSheets.append(screen) }
            presentNextSheet()
        case .tab(let tab): self.tab = tab
        case .sheet(let sheet):
            self.sheet = sheet
            if case .review(let job) = sheet, let pending = pendingFilamentJobs[job.id] { enqueueFilamentCheck(pending) }
        }
    }

    private func enqueueFilamentCheck(_ job: AtolyemKit.PrintJob) {
        let next = AppSheet.filamentCheck(job)
        if next != sheet && !pendingSheets.contains(next) { pendingSheets.append(next) }
    }

    func dismiss() { sheet = nil }

    /// Kapanırken sırada bekleyen sheet açılmaz; filament sorusu sonraki açılışta yeniden sorulur (FB-03).
    func closeAll() {
        pendingSheets.removeAll()
        sheet = nil
    }

    func presentNextSheet() {
        guard sheet == nil, !pendingSheets.isEmpty else { return }
        sheet = pendingSheets.removeFirst()
    }

    @discardableResult func open(_ url: URL) -> Bool { NSWorkspace.shared.open(url) }
}
