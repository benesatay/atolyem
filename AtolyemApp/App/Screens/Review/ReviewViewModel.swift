import Foundation
import AtolyemKit

/// Biten baskının "Beğendin mi?" sorusu. Basılan sürüm çoğunlukla zaten bağlıdır (yazıcıdan alınan dosya ya da
/// uygulamadan gönderim); bağlı değilse kullanıcı seçer ve teyit eder.
@MainActor final class ReviewViewModel: ScreenModel {
    private let initial: PrintJob
    @Published var version = ""
    @Published var confirmed = false
    @Published var source = ""
    @Published var note = ""

    init(job: PrintJob, app: AppModel) {
        initial = job
        super.init(app: app)
    }

    /// Dosya yazıcıdan sonradan alınırsa iş bu ekran açıkken de sürüme bağlanır.
    var job: PrintJob { app.jobs.first { $0.id == initial.id } ?? initial }

    var versions: [ArchiveVersion] { app.versions }

    var linkedVersion: ArchiveVersion? { app.versions.first { $0.id == job.version_id } }
    var isCancelled: Bool { job.state == "CANCELLED" }
    var isFailed: Bool { job.state == "FAILED" }
    var needsVersionChoice: Bool { !job.isLinked }
    /// Bağlantı yalnız bağlı sürümün kaynağı boşsa sorulur; aynı modelin sonraki baskıları onu kendiliğinden alır.
    var asksForSource: Bool { linkedVersion?.source.isEmpty == true }

    var title: String {
        guard let linkedVersion else { return app.title(for: job) }
        return app.projectName(linkedVersion.project)
    }

    var detail: String? { linkedVersion?.label }

    /// Seçilen sürüm teyit edilmeden kaydedilmez; beğenilen baskı nihai sürüm olacağı için sürümsüz olamaz.
    private var choiceIsSettled: Bool { version.isEmpty || confirmed }
    var canLike: Bool { !isBusy && !isFailed && (job.isLinked || (!version.isEmpty && confirmed)) }
    var canDislike: Bool { !isBusy && choiceIsSettled }

    // İş kuralı: docs/memory-bank/filament-feedback.md (FB-01).
    func save(liked: Bool) async -> Bool {
        let verdict: Verdict = isFailed ? .failed : (liked ? .final : .revise)
        let chosen = version, note = self.note
        let source = self.source.trimmingCharacters(in: .whitespacesAndNewlines)
        var current = job, versions = app.versions, sourced: ArchiveVersion?
        if needsVersionChoice, !chosen.isEmpty {
            let unlinked = current
            guard let version = app.data.version(chosen) else { show(error: "Sürüm bulunamadı; liste yenilendikten sonra yeniden deneyin."); return false }
            guard let linked = await app.perform({ try $0.linkJob(unlinked, version: version) }) else { return false }
            current = linked
        }
        if !source.isEmpty, let target = current.version_id.flatMap(app.data.version) {
            guard let updated = await app.perform({ try $0.setSource(target, url: source) }) else { return false }
            sourced = updated
            if let updated, let index = versions.firstIndex(where: { $0.id == updated.id }) { versions[index] = updated }
        }
        let linked = current, known = versions
        guard let reviewed = await app.perform({ try $0.review(linked, verdict: verdict.rawValue, note: note, versions: known) }) else { return false }
        let changed = reviewed.versions + (sourced.flatMap { source in reviewed.versions.contains { $0.id == source.id } ? nil : [source] } ?? [])
        let (job, build) = await joinBuild(reviewed.job, liked: liked)
        do {
            try await app.data.write(jobs: [job], builds: build.map { [$0] } ?? [], versions: changed, modelFeedback: reviewed.feedback.map { [$0] } ?? [])
        } catch {
            show(error: "Değerlendirme kaydedilemedi: " + AppFailure.describe(error))
            return false
        }
        showToast("Değerlendirme kaydedildi")
        return true
    }

    /// Sürümü yeni bağlanan baskı işine de katılır; son tablaysa işin beğenisi bu yanıttır (PB-05). İşe katılamazsa tek başına kalır.
    private func joinBuild(_ job: PrintJob, liked: Bool) async -> (PrintJob, PrintBuild?) {
        guard job.build_id == nil, let version = job.version_id.flatMap(app.data.version) else { return (job, nil) }
        let builds = app.data.builds, jobs = app.data.jobs
        guard let joined = await app.perform({ try? $0.linkBuild(job: job, version: version, builds: builds, jobs: jobs) }) ?? nil else { return (job, nil) }
        let updated = jobs.filter { $0.id != job.id } + [joined.job]
        guard !isFailed, BuildRules.progress(joined.build, jobs: updated).awaitsReview,
              let reviewed = try? BuildRules.review(joined.build, liked: liked, jobs: updated) else { return (joined.job, joined.build) }
        return (joined.job, reviewed)
    }
}
