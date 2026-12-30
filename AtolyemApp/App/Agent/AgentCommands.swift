import Foundation
import AtolyemKit

/// Ajanın araç çağrılarını ekranların kullandığı view model'lerle yürütür; arşive ve yazıcıya kendi yolu yoktur.
/// Hazırlık, ekrandaki `PreparationViewModel` üzerinden gider ve kullanıcı ilerlemeyi o sekmede görür.
@MainActor final class AgentCommands {
    private let app: AppModel
    private let preparation: PreparationViewModel
    private var inspectedDirectory: URL?
    private let control: PrintControlModel
    private let filaments: FilamentsViewModel
    private weak var coordinator: (any Coordinator<AppRoute>)?

    init(app: AppModel, preparation: PreparationViewModel, control: PrintControlModel, filaments: FilamentsViewModel,
         coordinator: (any Coordinator<AppRoute>)?) {
        self.app = app; self.preparation = preparation; self.control = control; self.filaments = filaments; self.coordinator = coordinator
    }

    /// Soketten gelen `{"name", "arguments"}` isteği; yanıt `AgentReply` JSON'udur.
    func handle(_ data: Data) async -> Data {
        let reply: AgentReply
        if let request = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let name = request["name"] as? String {
            reply = await call(name, request["arguments"] as? [String: Any] ?? [:])
        } else {
            reply = .failure("İstek okunamadı.")
        }
        return (try? JSONEncoder().encode(reply)) ?? Data()
    }

    func call(_ name: String, _ arguments: [String: Any]) async -> AgentReply {
        guard app.booted else { return .failure("Arşiv açık değil; Atölyem'de arşiv klasörünü kontrol edin.") }
        do {
            switch name {
            case AgentTools.openScreen:
                guard let screen = arguments["screen"] as? String, let tab = AppTab(rawValue: screen),
                      [.versions, .filaments].contains(tab), let coordinator, control.sendRequest == nil else {
                    return .failure("Sekme açılmadı.")
                }
                coordinator.show(.tab(tab))
                return try encode(AgentResult.Notice(message: tab.title))
            case AgentTools.searchProjects:
                guard let query = arguments["query"] as? String, !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return .failure("Arama metni gerekli.")
                }
                return try encode(app.projects.filter { $0.name.localizedCaseInsensitiveContains(query) }
                    .prefix(20).map { AgentResult.Project(id: $0.id, name: $0.name) })
            case AgentTools.status: return try await encode(status())
            case AgentTools.printHistory: return try await history(arguments)
            case AgentTools.listProjects: return try encode(app.projects.map { AgentResult.Project(id: $0.id, name: $0.name) })
            case AgentTools.listVersions:
                let project = arguments["project"] as? String
                return try encode(app.versions.filter { project == nil || $0.project == project }.map(AgentResult.Version.init))
            case AgentTools.cleanup: return try await encode(cleanup(arguments))
            case AgentTools.listFilaments: return try encode(app.filaments.map { AgentResult.Filament($0, products: app.filamentProducts) })
            case AgentTools.addFilament: return try await AgentFilaments(app: app, filaments: filaments, coordinator: coordinator).add(arguments)
            case AgentTools.updateFilament: return try await AgentFilaments(app: app, filaments: filaments, coordinator: coordinator).update(arguments)
            case AgentTools.prepareInspect: return try await encode(inspect(arguments))
            case AgentTools.prepareRun: return try await encode(prepare(arguments))
            case AgentTools.importVersion: return try await encode(importVersion(arguments))
            case AgentTools.requestPrint: return try await encode(requestPrint(arguments))
            case AgentTools.closePrintDialog: return try encode(closePrintDialog(arguments))
            case AgentTools.previewPlates: return try await AgentPreviews(app: app).plates(arguments)
            case AgentTools.previewToolpath: return try await AgentPreviews(app: app).toolpath(arguments)
            default: return .failure("Bilinmeyen araç: " + name)
            }
        } catch {
            return .failure(ArchiveError.describe(error))
        }
    }

    // MARK: - Durum

    private func status() async -> AgentResult.Status {
        let recent = app.jobs.sorted { $0.started > $1.started }.prefix(5)
        let details = await app.printDetails(for: recent.filter(\.isEnded))
        let report = app.report
        let dialog = control.sendRequest.map {
            AgentResult.PrintDialog(version: $0.version.id, plate: control.plate, phase: control.sendPhase, failure: control.sendFailure)
        }
        let jobs = recent.map {
            AgentResult.Job(id: $0.id, title: app.title(for: $0), state: $0.state, started: $0.started, ended: $0.ended,
                            version: $0.version_id, verdict: $0.verdict, detailsPending: details[$0.id]?.pending)
        }
        return AgentResult.Status(connection: app.connection, state: report.gcode_state, progress: report.mc_percent.map { Int($0) },
                                  remainingMinutes: report.mc_remaining_time.map { Int($0) }, layer: report.layer_num.map { Int($0) },
                                  totalLayers: report.total_layer_num.map { Int($0) }, task: report.subtask_name, hasError: report.hasActiveError,
                                  sendBlocker: control.sendBlocker, printDialog: dialog, recentJobs: Array(jobs))
    }

    private func history(_ arguments: [String: Any]) async throws -> AgentReply {
        let offset = arguments["offset"] as? Int ?? 0, limit = arguments["limit"] as? Int ?? AgentTools.historyLimit
        guard offset >= 0, (1...AgentTools.historyLimit).contains(limit) else {
            throw ArchiveError("Başlangıç sıfır veya daha büyük, sayfa boyutu 1 ile \(AgentTools.historyLimit) arasında olmalı.")
        }
        try app.data.ready()
        let jobs = app.printHistory(project: arguments["project"] as? String, version: arguments["version"] as? String, job: arguments["job"] as? String)
        let page = Array(jobs.dropFirst(offset).prefix(limit))
        let inventory = app.filaments, builds = app.builds
        let details = await app.printDetails(for: page)
        var attempts = page.map { job in
            let spools = job.filaments.map { used in
                let spool = inventory.first { $0.id == used.filament_id }
                return AgentResult.Attempt.Spool(id: used.filament_id, brand: spool?.brand, material: spool?.material,
                                                 color: used.color.isEmpty ? spool?.color : used.color, profile: spool?.profile)
            }
            let detail = details[job.id]
            return AgentResult.Attempt(job: job.id, project: job.project, version: job.version_id, state: job.state, ended: job.ended,
                                       plate: job.sentPlate, jobVerdict: job.verdict, buildVerdict: builds.first { $0.id == job.build_id }?.verdict,
                                       filaments: spools, lesson: detail?.lesson, issue: detail?.issue, detailsPending: detail?.pending == true)
        }
        while true {
            let next = offset + attempts.count
            let reply = try encode(AgentResult.PrintHistory(attempts: attempts, nextOffset: next < jobs.count ? next : nil))
            if try JSONEncoder().encode(reply).count <= AgentSocket.maxMessage { return reply }
            guard attempts.count > 1 else { throw ArchiveError("Baskı kaydı yanıt sınırını aşıyor.") }
            attempts.removeLast()
        }
    }

    // MARK: - Temizlik

    // İş kuralı: docs/memory-bank/print-builds.md (PB-10), kit reposunda.
    private func cleanup(_ arguments: [String: Any]) async throws -> AgentResult.Cleanup {
        let cleanup = try await app.cleanups.clean(versionIDs: arguments["versions"] as? [String] ?? [], projectIDs: arguments["projects"] as? [String] ?? [])
        return AgentResult.Cleanup(id: cleanup.id, versions: cleanup.versions.map(\.id), projects: cleanup.projects.map(\.id),
                                   message: "Silindi; Sürümler ekranındaki \"Son temizlikler\" listesinden 30 gün geri alınabilir.")
    }

    // MARK: - Hazırlık

    private func inspect(_ arguments: [String: Any]) async throws -> AgentResult.Inspection {
        let link = arguments["link"] as? String ?? ""
        let file = try (arguments["file"] as? String).map(existingFile)
        guard !link.isEmpty || file != nil else { throw ArchiveError("MakerWorld bağlantısı (`link`) ya da 3MF'in yolu (`file`) gerekli.") }
        guard !preparation.working else { throw ArchiveError(Feedback.busyText) }
        inspectedDirectory = nil
        preparation.reset()
        coordinator?.show(.tab(.preparation))
        preparation.link = link
        if let profileID = arguments["profileID"] as? String, !profileID.isEmpty { preparation.profileID = profileID }
        preparation.localFile = file
        await preparation.inspect()
        if let failure = preparation.failure { throw ArchiveError(failure) }
        guard let source = preparation.source else { throw ArchiveError("Dosya incelenemedi.") }
        inspectedDirectory = source.directory
        let slots = source.slots.map { slot in
            AgentResult.Slot(slot: slot.id, material: slot.material, options: preparation.options(for: slot).map {
                AgentResult.SlotOption(filament: $0.id, label: $0.displayLabel, profiles: preparation.profileNames(for: slot, filamentID: $0.id))
            })
        }
        return AgentResult.Inspection(file: source.fileName, title: source.info.title, plates: source.plates.map { AgentResult.SourcePlate(number: $0.number, name: $0.name) },
                                      slots: slots, settings: AgentResult.Settings(preparation.settings), objects: source.objects.map(AgentResult.SourceObject.init),
                                      otherDownloads: source.otherDownloads, layerStops: source.layerStops)
    }

    private func prepare(_ arguments: [String: Any]) async throws -> AgentResult.Prepared {
        guard let source = preparation.source, source.directory == inspectedDirectory else {
            throw ArchiveError("Önce `prepare_inspect` ile dosyayı inceleyin.")
        }
        guard !preparation.working else { throw ArchiveError(Feedback.busyText) }
        guard preparation.prepared == nil else { throw ArchiveError("Bu inceleme zaten arşivlendi; yeni hazırlık için `prepare_inspect`'i yeniden çağırın.") }
        let mode = try AgentPreparationMode(arguments)
        if mode.dryRun {
            return try await preparation.withTrial { trial in
                try await run(arguments, source: source, preparation: trial, mode: mode)
            }
        }
        return try await run(arguments, source: source, preparation: preparation, mode: mode)
    }

    private func run(_ arguments: [String: Any], source: PreparedSource, preparation: PreparationViewModel,
                     mode: AgentPreparationMode) async throws -> AgentResult.Prepared {
        let overrides = try arguments["overrides"].map { try AgentOverrides.parse($0, objects: source.objects) }
        let settings = try (arguments["settings"] as? [String: Any]).map { try AgentOverrides.sliceSettings($0, base: preparation.settings) }
        switch try target(arguments) {
        case .existing(let id): preparation.project = id
        case .new(let id, let title): preparation.project = ""; preparation.projectID = id; preparation.title = title
        }
        let assignments = arguments["assignments"] as? [[String: Any]] ?? []
        for slot in source.slots {
            guard let entry = assignments.first(where: { $0["slot"] as? Int == slot.id }), let filament = entry["filament"] as? String else {
                throw ArchiveError("Yuva \(slot.id) için makara atanmadı.")
            }
            guard preparation.options(for: slot).contains(where: { $0.id == filament }) else {
                throw ArchiveError("Yuva \(slot.id) (\(slot.material)) için \(filament) kullanılabilir bir makara değil.")
            }
            preparation.selectFilament(filament, slot: slot)
            if let profile = entry["profile"] as? String {
                guard preparation.profileNames(for: slot).contains(profile) else { throw ArchiveError("Yuva \(slot.id) için \(profile) profili uygun değil.") }
                preparation.profiles[slot.id] = profile
            }
        }
        preparation.plate = try plate(arguments, preparation: preparation)
        preparation.modelLink = arguments["modelLink"] as? String ?? ""
        preparation.variantName = arguments["variant"] as? String ?? ""
        if let settings { preparation.settings = settings }
        if let overrides { preparation.overrides = overrides }
        await preparation.prepare(dryRun: mode.dryRun, supportSplitZ: mode.supportSplitZ)
        if let failure = preparation.failure { throw ArchiveError(failure) }
        if mode.dryRun {
            return AgentResult.Prepared(version: nil, plates: preparation.plates.map(AgentResult.Plate.init),
                                        filamentWarnings: preparation.filamentWarnings, dryRun: true, supportInterface: preparation.supportInterface)
        }
        guard let version = preparation.prepared else { throw ArchiveError("Sürüm arşivlenemedi.") }
        return AgentResult.Prepared(version: AgentResult.Version(version), plates: preparation.plates.map(AgentResult.Plate.init), filamentWarnings: preparation.filamentWarnings)
    }

    private func plate(_ arguments: [String: Any], preparation: PreparationViewModel) throws -> Int? {
        let number = arguments["plate"] as? Int, name = arguments["plateName"] as? String
        guard number == nil || name == nil else { throw ArchiveError("`plate` ya da `plateName`'den yalnız biri verilir.") }
        if let number {
            guard preparation.plateNumbers.contains(number) else { throw ArchiveError("Kaynakta Plaka \(number) yok.") }
            return number
        }
        guard let name else { return nil }
        guard let found = preparation.plateNumber(named: name) else { throw ArchiveError("Adı \(name) olan tek bir plaka yok.") }
        return found
    }

    // MARK: - Dosya ekleme

    private func importVersion(_ arguments: [String: Any]) async throws -> AgentResult.Imported {
        let model = ImportVersionViewModel(app: app)
        let project: String
        switch try target(arguments) {
        case .existing(let id): model.project = id; project = id
        case .new(let id, let title): model.project = ImportVersionViewModel.newProjectTag; model.newProjectName = title; project = id
        }
        if let variant = arguments["variant"] as? String, !variant.isEmpty { model.variant = variant }
        model.useModelFile(try existingFile(arguments["modelPath"] as? String ?? "").path)
        model.useSlicedFile(try existingFile(arguments["slicedPath"] as? String ?? "").path)
        model.source = arguments["source"] as? String ?? ""
        model.note = arguments["note"] as? String ?? ""
        model.confirmed = arguments["sameJob"] as? Bool == true
        guard model.confirmed else { throw ArchiveError("İki dosyanın aynı baskıya ait olduğu `sameJob` ile teyit edilmeli.") }
        guard model.canSave else { throw ArchiveError(Feedback.busyText) }
        guard await model.save() else { throw ArchiveError(app.feedback.error ?? "Sürüm arşivlenemedi.") }
        guard let version = app.versions.filter({ $0.project == project && $0.variant == model.variant }).max(by: { $0.number < $1.number }) else {
            throw ArchiveError("Sürüm arşivlendi ama listede bulunamadı.")
        }
        coordinator?.show(.tab(.preparation))
        await preparation.display(version)
        return AgentResult.Imported(version: AgentResult.Version(version), filamentWarnings: model.filamentFindings.warnings.map(\.message))
    }

    // MARK: - Baskı

    // İş kuralı: docs/memory-bank/print-delivery.md (PD-05).
    private func requestPrint(_ arguments: [String: Any]) async throws -> AgentResult.Notice {
        guard let id = arguments["version"] as? String, let version = app.versions.first(where: { $0.id == id }) else {
            throw ArchiveError("Sürüm bulunamadı.")
        }
        guard control.sendRequest == nil else { throw ArchiveError("Yazdır sayfası zaten açık.") }
        if let blocker = control.sendBlocker { throw ArchiveError(blocker) }
        await control.requestSend(version)
        guard control.sendRequest?.version.id == id else { throw ArchiveError(app.feedback.error ?? "Yazdır sayfası açılamadı.") }
        return AgentResult.Notice(message: "Yazdır sayfası açıldı. Tabla ve makara teyidi ile gönderim kullanıcıda; sonucu `status` gösterir.")
    }

    private func closePrintDialog(_ arguments: [String: Any]) throws -> AgentResult.Notice {
        guard let version = arguments["version"] as? String, !version.isEmpty else {
            throw ArchiveError("Açık Yazdır sayfasının sürüm kimliği gerekli.")
        }
        try control.closePendingSend(versionID: version)
        return AgentResult.Notice(message: "Yazdır sayfası kapatıldı.")
    }

    // MARK: - Yardımcılar

    private enum Target { case existing(String), new(id: String, title: String) }

    private func target(_ arguments: [String: Any]) throws -> Target {
        let project = arguments["project"] as? String ?? ""
        let title = (arguments["newProjectTitle"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard project.isEmpty != title.isEmpty else { throw ArchiveError("`project` ya da `newProjectTitle`'dan yalnız biri verilir.") }
        if !project.isEmpty {
            guard app.projects.contains(where: { $0.id == project }) else { throw ArchiveError("Proje bulunamadı: " + project) }
            return .existing(project)
        }
        let id = ProjectName.slug(title)
        guard !id.isEmpty else { throw ArchiveError("Proje adından kimlik üretilemedi.") }
        // İş kuralı: docs/memory-bank/print-builds.md (PB-09).
        let same = app.projects.filter { $0.id == id || ProjectName.slug($0.name) == id }.map(\.id)
        guard same.isEmpty else {
            throw ArchiveError("Bu adda proje var (" + same.joined(separator: ", ") + "); yeni proje açılmaz, sürümü eklemek için `project` ile bu kimliği ver.")
        }
        return .new(id: id, title: title)
    }

    private func existingFile(_ path: String) throws -> URL {
        guard path.hasPrefix("/"), FileManager.default.fileExists(atPath: path) else { throw ArchiveError("Dosya bulunamadı: " + (path as NSString).lastPathComponent) }
        return URL(fileURLWithPath: path)
    }

    private func encode<T: Encodable>(_ value: T) throws -> AgentReply { try AgentReply.json(value) }
}
