import Foundation
import AtolyemKit

/// Uygulamadan gönderilmemiş baskının dosyasını yazıcının SD kartından alıp sürüm yapar, baskıyı sürüme ve işin tablasına bağlar.
@MainActor final class PrintedFileCapture {
    private unowned let app: AppModel
    /// Bitiş raporunda `gcode_file` boş geldiği için baskı sürerken tutulur; dosya bitişte bunlarla aranır.
    private var hints: (file: String?, task: String?) = (nil, nil)
    private var retriedSession: UUID?

    init(app: AppModel) { self.app = app }

    /// Çalışan baskının dosya ve görev adını tutar; yazıcı boşalınca unutur. Bu rapora kadar bilinen adları döner.
    func track(_ report: PrinterReport) -> (file: String?, task: String?) {
        let state = report.gcode_state ?? ""
        if JobState.stoppable.contains(state) {
            if let file = report.gcode_file, !file.isEmpty { hints.file = file }
            if let task = report.subtask_name, !task.isEmpty { hints.task = task }
        }
        let known = hints
        if JobState.sendable.contains(state) { hints = (nil, nil) }
        return known
    }

    /// Değerlendirme bekleyen ama dosyası alınamamış işler her bağlantıda bir kez daha denenir.
    func retryPending(session: UUID) async {
        guard retriedSession != session else { return }
        retriedSession = session
        let pending = app.data.jobs.filter { $0.awaitsReview && !$0.isLinked }.map(\.id)
        guard !pending.isEmpty else { return }
        for job in pending { await capture(job: job) }
        await app.refresh()
    }

    /// Bulunamazsa ya da alınamazsa iş kayıtlı kalır; değerlendirme ekranında sürüm elle seçilebilir.
    func capture(job id: String, file: String? = nil, task: String? = nil) async {
        guard let channel = app.channel, let job = app.data.job(id), ArchiveStore.needsPrintedFile(job) else { return }
        var file = file, task = task
        // Bellekteki ad uygulama baskı sürerken yeniden açılınca kaybolur; arşiv işin adını baskı başından beri tutar.
        if file == nil, let stored = try? await app.archive({ $0.jobFile(id) }), !stored.isEmpty {
            if stored.lowercased().hasSuffix(".3mf") { file = stored } else { task = task ?? stored }
        }
        let candidates = PrinterProtocolValues.printedFileCandidates(gcodeFile: file, subtaskName: task)
        guard let target = try? await app.archive({ $0.incomingFile() }) else { return }
        do {
            guard let found = try await channel.download(candidates, to: URL(fileURLWithPath: target)) else {
                try? FileManager.default.removeItem(atPath: target)
                app.feedback.showToast("Basılan dosya yazıcıda bulunamadı", info: true)
                return
            }
            let versions = app.versions, builds = app.data.builds, jobs = app.data.jobs
            let result = try await app.archive { store -> (PrintedVersion, PrintJob, PrintBuild?)? in
                guard let printed = try store.archivePrinted(job: job, file: target, name: found, versions: versions) else { return nil }
                // İşe bağlanamayan baskı sürüme bağlı kalır; tek başına değerlendirilir.
                let linked = try? store.linkBuild(job: printed.job, version: printed.version, builds: builds, jobs: jobs)
                return (printed, linked?.job ?? printed.job, linked?.build)
            }
            if let (printed, linked, build) = result {
                try await app.data.write(jobs: [linked], builds: build.map { [$0] } ?? [], projects: printed.project.map { [$0] } ?? [],
                                         versions: printed.isNew ? [printed.version] : [])
            }
        } catch {
            try? FileManager.default.removeItem(atPath: target)
            app.feedback.show(error: "Basılan dosya arşivlenemedi: " + PrintControlModel.describe(error))
        }
    }
}
