import Foundation
import AtolyemKit

/// Kayıt dosyasıyla yerel arşivi bir araya getiren işlemler.
extension AppModel {
    struct PrintDetail: Sendable {
        let lesson: PrintLesson?
        let issue: String?

        var pending: Bool { lesson == nil && issue == nil }
    }

    func printHistory(project: String? = nil, version: String? = nil, job: String? = nil) -> [PrintJob] {
        jobs.filter {
            $0.isEnded && (project == nil || $0.project == project)
                && (version == nil || $0.version_id == version) && (job == nil || $0.id == job)
        }.sorted { ($0.ended ?? $0.started, $0.id) > ($1.ended ?? $1.started, $1.id) }
    }

    func printDetails(for attempts: [PrintJob]) async -> [String: PrintDetail] {
        guard !attempts.isEmpty else { return [:] }
        // Tek bir bozuk dosya diğer baskıların sonuçlarını gizlememeli. Hata ayrıntısı yerel yol içerebilir.
        let unreadable = PrintDetail(lesson: nil, issue: "Baskı ayrıntıları okunamadı.")
        do {
            return try await archive { store in
                var details: [String: PrintDetail] = [:]
                for job in attempts {
                    do { details[job.id] = PrintDetail(lesson: try store.printLesson(for: job), issue: nil) }
                    catch { details[job.id] = unreadable }
                }
                return details
            }
        } catch {
            return Dictionary(uniqueKeysWithValues: attempts.map { ($0.id, unreadable) })
        }
    }

    /// Arşivin döndürdüğü proje ve sürüm kayıtlarını kayıt dosyasına yazar; hata gösterilir ve `false` döner.
    func save(projects: [Project] = [], versions: [ArchiveVersion] = []) async -> Bool {
        do {
            try await data.write(projects: projects, versions: versions)
            return true
        } catch {
            feedback.show(error: "Kayıt yazılamadı: " + AppFailure.describe(error))
            return false
        }
    }

    /// Yeni proje ilk sürümüyle tek yazımda kayıtlara gider; yazılamazsa ikisi de arşivden geri alınır, boş proje kalmaz.
    // İş kuralı: docs/memory-bank/print-builds.md (PB-09).
    func write(newProject project: Project, version: ArchiveVersion) async throws {
        do {
            try await data.write(projects: [project], versions: [version])
        } catch {
            _ = try? await archive { store in
                _ = try store.removeVersion(version, jobs: [])
                try store.removeEmptyProject(project.id, versions: [])
            }
            throw error
        }
    }

    /// `write(newProject:version:)`'ın hatası gösterilir ve `false` döner.
    func save(newProject project: Project, version: ArchiveVersion) async -> Bool {
        do {
            try await write(newProject: project, version: version)
            return true
        } catch {
            feedback.show(error: "Kayıt yazılamadı: " + AppFailure.describe(error))
            return false
        }
    }

    /// Kaydı yazılamayacak dosya arşive girmez; kayıtlar okunmadıysa neden gösterilir.
    func recordsReady() -> Bool {
        do { try data.ready(); return true } catch {
            feedback.show(error: AppFailure.describe(error))
            return false
        }
    }

    /// Biten işin sürümündeki dilimin plaka gramı; dosya okunamazsa düşüm yapılmaz, kalan yaklaşık olur.
    func slicedGrams(_ job: PrintJob?) async -> Double? {
        guard let job, let id = job.version_id, !id.isEmpty,
              let previews = try? await archive({ try ThreeMF.platePreviews($0.verifiedFile(id, sliced: true)) }) else { return nil }
        return FilamentRules.slicedGrams(previews, plate: job.filaments.first?.plate)
    }

    /// Gözlemin kaydı beklemeden listeye işlenir; rezervasyondan kalan makaralar serbest bırakılır, biten baskının gramı
    /// makaradan aynı yazımda düşülür.
    func record(_ result: JobObservation, grams: Double?) throws {
        var jobs = result.job.map { [$0] } ?? []
        var spools: [Filament] = []
        if let removed = result.removed {
            let remaining = data.jobs.filter { $0.id != removed.id && $0.id != result.job?.id } + jobs
            spools = FilamentRules.release(removed, inventory: data.filaments, jobs: remaining)
        }
        if result.ended, let job = result.job,
           let consumed = FilamentRules.consume(job, grams: grams, progress: result.progress, runout: result.runout, inventory: data.filaments,
                                                jobs: data.jobs.filter { $0.id != job.id } + [job]) {
            jobs = [consumed.job]
            spools = spools.filter { spool in !consumed.filaments.contains { $0.id == spool.id } } + consumed.filaments
        }
        guard !jobs.isEmpty || result.removed != nil else { return }
        try data.record(jobs: jobs, spools: spools, deletingJobs: result.removed.map { [$0.id] } ?? [])
    }
}
