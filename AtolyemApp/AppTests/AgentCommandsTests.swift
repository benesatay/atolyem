import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor final class AgentCommandsTests: XCTestCase {
    private static let secrets = ["SERIAL-SECRET", "DEVICE-KEY-SECRET", "/arsiv/yol/model.3mf", "/arsiv/yol/sliced.gcode.3mf", "SHA-SECRET"]
    private var test: TestApp!
    private var app: AppModel!
    private var coordinator: FakeCoordinator!
    private var control: PrintControlModel!
    private var commands: AgentCommands!
    private var preparation: PreparationViewModel!
    private var filaments: FilamentsViewModel!

    override func setUp() async throws {
        test = TestApp()
        app = test.model
        coordinator = FakeCoordinator()
        control = PrintControlModel(app: app, coordinator: coordinator)
        preparation = PreparationViewModel(app: app, control: control, coordinator: coordinator)
        filaments = FilamentsViewModel(app: app, coordinator: coordinator)
        commands = AgentCommands(app: app, preparation: preparation, control: control, filaments: filaments, coordinator: coordinator)
    }

    override func tearDown() async throws {
        test.tearDown()
    }

    private func object(_ reply: AgentReply) throws -> [String: Any] {
        XCTAssertFalse(reply.isError, reply.text)
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(reply.text.utf8)) as? [String: Any])
    }

    private func importFixture() async throws -> ArchiveVersion {
        try await test.importVersion(model: Fixture.file("model.3mf"), sliced: Fixture.file("plates.gcode.3mf"))
    }

    func testScopedSearchAndNavigation() async throws {
        try await test.startArchive()
        let version = try await importFixture()
        let query = app.projectName(version.project)
        let reply = await commands.call(AgentTools.searchProjects, ["query": query])
        let matches = try JSONDecoder().decode([[String: String]].self, from: Data(reply.text.utf8))
        XCTAssertEqual(matches, [["id": version.project, "name": query]])
        let missing = await commands.call(AgentTools.searchProjects, ["query": UUID().uuidString])
        XCTAssertEqual(missing.text, "[]")
        let denied = await commands.call(AgentTools.openScreen, ["screen": "settings"])
        XCTAssertTrue(denied.isError)
        XCTAssertTrue(coordinator.routes.isEmpty)
        let opened = await commands.call(AgentTools.openScreen, ["screen": "versions"])
        XCTAssertFalse(opened.isError)
        XCTAssertEqual(coordinator.routes, [.tab(.versions)])
    }

    func testClosedArchiveRefusesEveryTool() async {
        let reply = await commands.call(AgentTools.status, [:])
        XCTAssertTrue(reply.isError)
    }

    /// Ajana dönen alanlar sabittir; erişim kodu, IP, seri, `device_key`, özet ve dosya yolu hiçbir yanıta girmez.
    func testRepliesCarryOnlyTheAllowedFields() async throws {
        try await test.startArchive()
        app.connectedSerial = "SERIAL-SECRET"
        app.monitor = Fixture.monitor("RUNNING")
        let version = try await importFixture()
        let stored = try await app.archive { try $0.files(version.id) }
        let files = try XCTUnwrap(stored)
        test.put(jobs: [PrintJob(id: "j1", version_id: version.id, project: "test", variant: "standart", number: 1, state: "RUNNING",
                                 started: "2026-01-01T00:00:00Z", link_evidence: "sent")])

        let status = await commands.call(AgentTools.status, [:])
        XCTAssertEqual(Set(try object(status).keys), ["connection", "state", "hasError", "sendBlocker", "recentJobs"])
        let job = try XCTUnwrap((try object(status)["recentJobs"] as? [[String: Any]])?.first)
        XCTAssertEqual(Set(job.keys), ["id", "title", "state", "started", "version"])
        let versions = await commands.call(AgentTools.listVersions, ["project": "test"])
        let listed = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(versions.text.utf8)) as? [[String: Any]])
        XCTAssertEqual(Set(try XCTUnwrap(listed.first).keys), ["id", "project", "label", "created", "final"])
        let filaments = await commands.call(AgentTools.listFilaments, [:]), projects = await commands.call(AgentTools.listProjects, [:])
        for reply in [status, versions, filaments, projects] {
            XCTAssertFalse(reply.isError, reply.text)
            for secret in Self.secrets + [files.path, files.sliced, files.sha] { XCTAssertFalse(reply.text.contains(secret.replacingOccurrences(of: "/", with: "\\/")), secret) }
        }
    }

    func testHistoryReturnsOnlyEndedAttemptsWithStablePagesAndCombinedFilters() async throws {
        try await test.startArchive()
        let version = try await importFixture()
        let states = ["FINISH", "FAILED", "CANCELLED", "PAUSE", "RUNNING", "prepared", "sent"]
        test.put(jobs: states.enumerated().map { index, state in
            PrintJob(id: "attempt_\(index)", version_id: index == 0 ? nil : version.id, project: index == 0 ? nil : version.project,
                     state: state, started: "2026-01-01T00:00:00Z", link_evidence: "unmatched",
                     filaments: [JobFilament(filament_id: "missing", plate: 1)], build_plate: 4)
        })
        let first = try object(await commands.call(AgentTools.printHistory, ["limit": 2]))
        let attempts = try XCTUnwrap(first["attempts"] as? [[String: Any]])
        XCTAssertEqual(attempts.compactMap { $0["state"] as? String }, ["CANCELLED", "FAILED"])
        XCTAssertTrue(attempts.allSatisfy { $0["plate"] == nil && $0["detailsPending"] as? Bool == true })
        let offset = try XCTUnwrap(first["nextOffset"] as? Int)
        XCTAssertEqual(offset, 2)
        let last = try object(await commands.call(AgentTools.printHistory, ["offset": offset]))
        XCTAssertNil(last["nextOffset"])
        let remaining = try XCTUnwrap(last["attempts"] as? [[String: Any]])
        XCTAssertEqual(remaining.compactMap { $0["state"] as? String }, ["FINISH"])
        XCTAssertNil(remaining.first?["jobVerdict"])
        XCTAssertNil(remaining.first?["buildVerdict"])
        XCTAssertEqual(remaining.first?["filaments"] as? [[String: String]], [["id": "missing"]])
        let filters = ["project": version.project, "version": version.id, "job": "attempt_1"]
        let match = try object(await commands.call(AgentTools.printHistory, filters))
        XCTAssertEqual((match["attempts"] as? [[String: Any]])?.compactMap { $0["job"] as? String }, ["attempt_1"])
        for key in filters.keys {
            var mismatched = filters
            mismatched[key] = "absent"
            let empty = try object(await commands.call(AgentTools.printHistory, mismatched))
            XCTAssertEqual((empty["attempts"] as? [Any])?.count, 0)
        }
        for invalid in [["limit": 0], ["limit": 11], ["offset": -1]] {
            let reply = await commands.call(AgentTools.printHistory, invalid)
            XCTAssertTrue(reply.isError)
        }
    }

    func testHistorySeparatesBuildAndJobVerdictsAndReadsOnlyMatchingLocalLessons() async throws {
        try await test.startArchive()
        let version = try await importFixture()
        let spool = try test.addFilament(brand: "Porima", material: "PLA", color: "Siyah", hex: "000000", profile: "GFL99")
        let build = PrintBuild(id: "build", project: version.project, created: version.created, verdict: PrintBuild.disliked)
        test.store.put([build])
        test.put(jobs: ["good", "invalid", "pending"].map { id in
            PrintJob(id: id, version_id: version.id, project: version.project, state: "FINISH", started: version.created,
                     ended: "2026-12-16T17:02:00Z", verdict: "final", note: Self.secrets.joined(), link_evidence: "sent_from_app",
                     filaments: [JobFilament(filament_id: spool.id, plate: 2)], build_id: build.id, build_plate: 1)
        })
        let folder = URL(fileURLWithPath: try projectFolder("test/diagnostics/print_results"))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let text = """
        {"job":"good","version":"\(version.id)","plate":2,"confirmed":["Ölçü tuttu"],"observations":[],"experiments":[],"unknown":[]}
        """
        for id in ["good", "invalid"] {
            try text.write(to: folder.appendingPathComponent(id + ".json"), atomically: true, encoding: .utf8)
        }
        let reply = await commands.call(AgentTools.printHistory, [:])
        let rows = try XCTUnwrap(try object(reply)["attempts"] as? [[String: Any]])
        let good = try XCTUnwrap(rows.first { $0["job"] as? String == "good" })
        XCTAssertEqual(Set(good.keys), ["job", "version", "project", "plate", "state", "ended", "jobVerdict", "buildVerdict",
                                        "filaments", "lesson", "detailsPending"])
        XCTAssertEqual(good["plate"] as? Int, 2)
        XCTAssertEqual(good["jobVerdict"] as? String, "final")
        XCTAssertEqual(good["buildVerdict"] as? String, "disliked")
        XCTAssertEqual(good["filaments"] as? [[String: String]], [["id": spool.id, "brand": "Porima", "material": "PLA",
                                                                  "color": "Siyah", "profile": "GFL99"]])
        XCTAssertEqual((good["lesson"] as? [String: Any])?["confirmed"] as? [String], ["Ölçü tuttu"])
        XCTAssertEqual(good["detailsPending"] as? Bool, false)
        let invalid = try XCTUnwrap(rows.first { $0["job"] as? String == "invalid" })
        XCTAssertNil(invalid["lesson"])
        XCTAssertNotNil(invalid["issue"])
        let pending = try XCTUnwrap(rows.first { $0["job"] as? String == "pending" })
        XCTAssertEqual(pending["detailsPending"] as? Bool, true)
        XCTAssertNil(pending["issue"])
        let status = try object(await commands.call(AgentTools.status, [:]))
        let recent = try XCTUnwrap(status["recentJobs"] as? [[String: Any]])
        XCTAssertEqual(recent.first { $0["id"] as? String == "good" }?["detailsPending"] as? Bool, false)
        XCTAssertEqual(recent.first { $0["id"] as? String == "pending" }?["detailsPending"] as? Bool, true)
        let root = try XCTUnwrap(app.root)
        for secret in Self.secrets + [root] {
            XCTAssertFalse(reply.text.contains(secret.replacingOccurrences(of: "/", with: "\\/")))
        }
    }

    func testRequestPrintOnlyOpensTheConfirmationSheet() async throws {
        try await test.startArchive()
        let version = try await importFixture()
        let channel = FakeChannel()
        app.channel = channel
        app.monitor = Fixture.monitor("IDLE", error: 0)

        let reply = await commands.call(AgentTools.requestPrint, ["version": version.id])
        XCTAssertFalse(reply.isError, reply.text)
        XCTAssertEqual(control.sendRequest?.version.id, version.id)
        XCTAssertEqual(coordinator.routes.last, .sheet(.sendToPrinter(try XCTUnwrap(control.sendRequest))))
        XCTAssertTrue(channel.uploads.isEmpty)
        XCTAssertTrue(channel.commands.isEmpty)

        let again = await commands.call(AgentTools.requestPrint, ["version": version.id])
        XCTAssertEqual(again, .failure("Yazdır sayfası zaten açık."))
    }

    func testClosePrintDialogMakesRoomForCleanupConsentAndTheNextVersion() async throws {
        try await test.startArchive()
        let previous = try await importFixture()
        let next = try await importFixture()
        let channel = FakeChannel()
        app.channel = channel
        app.monitor = Fixture.monitor("IDLE", error: 0)
        let router = AppRouter()
        let control = PrintControlModel(app: app, coordinator: router)
        let commands = AgentCommands(app: app, preparation: preparation, control: control, filaments: filaments, coordinator: router)
        let directory = "/tmp/atolyem-" + UUID().uuidString.prefix(8)
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let path = directory + "/agent.sock"
        var prompts: [Bool] = []
        let host = AgentHost(defaults: test.defaults, feedback: app.feedback, path: path, prompt: { _, _, sensitive, _ in
            guard !router.isPresenting else { return false }
            prompts.append(sensitive)
            return !sensitive
        }) { await commands.handle($0) }
        host.start()
        host.setEnabled(true)
        defer { host.stop() }
        func send(_ tool: String, version: String) async -> AgentReply {
            await Task.detached {
                let args = tool == AgentTools.cleanup ? ["versions": [version]] as [String: Any] : ["version": version]
                return AgentBridge.forward(tool, args, path: path)
            }.value
        }

        let opened = await send(AgentTools.requestPrint, version: previous.id)
        XCTAssertFalse(opened.isError, opened.text)
        let oldRequest = try XCTUnwrap(control.sendRequest)
        XCTAssertEqual(router.sheet, .sendToPrinter(oldRequest))
        let blocked = await send(AgentTools.cleanup, version: previous.id)
        XCTAssertTrue(blocked.isError)
        XCTAssertTrue(prompts.isEmpty)

        let mismatch = await send(AgentTools.closePrintDialog, version: next.id)
        XCTAssertTrue(mismatch.isError)
        XCTAssertEqual(router.sheet, .sendToPrinter(oldRequest))
        let closed = await send(AgentTools.closePrintDialog, version: previous.id)
        XCTAssertFalse(closed.isError, closed.text)
        XCTAssertNil(router.sheet)
        XCTAssertNil(control.sendRequest)
        XCTAssertNil(control.plates)
        XCTAssertTrue(prompts.isEmpty)

        let denied = await send(AgentTools.cleanup, version: previous.id)
        XCTAssertTrue(denied.isError)
        XCTAssertEqual(prompts, [false, true])
        XCTAssertEqual(Set(app.versions.map(\.id)), [previous.id, next.id])
        XCTAssertTrue(app.data.cleanups.isEmpty)

        let reopened = await send(AgentTools.requestPrint, version: next.id)
        XCTAssertFalse(reopened.isError, reopened.text)
        control.cancelSend(presentationID: oldRequest.presentationID)
        XCTAssertEqual(control.sendRequest?.version.id, next.id)
        XCTAssertEqual(router.sheet, .sendToPrinter(try XCTUnwrap(control.sendRequest)))
        XCTAssertTrue(channel.uploads.isEmpty)
        XCTAssertTrue(channel.commands.isEmpty)
    }

    func testClosePrintDialogRefusesActivePrintAndOtherSheets() async throws {
        try await test.startArchive()
        let version = try await importFixture()
        let channel = FakeChannel()
        app.channel = channel
        app.monitor = Fixture.monitor("IDLE")
        let opened = await commands.call(AgentTools.requestPrint, ["version": version.id])
        XCTAssertFalse(opened.isError, opened.text)

        app.monitor = Fixture.monitor("RUNNING")
        let active = await commands.call(AgentTools.closePrintDialog, ["version": version.id])
        XCTAssertTrue(active.isError)
        XCTAssertEqual(control.sendRequest?.version.id, version.id)
        XCTAssertEqual(coordinator.dismissals, 0)

        app.monitor = Fixture.monitor("IDLE")
        coordinator.show(.sheet(.importVersion))
        let replaced = await commands.call(AgentTools.closePrintDialog, ["version": version.id])
        XCTAssertTrue(replaced.isError)
        XCTAssertTrue(coordinator.isPresenting(.sheet(.importVersion)))
        XCTAssertEqual(coordinator.dismissals, 0)
        XCTAssertTrue(channel.commands.isEmpty)
    }

    /// PD-06: temizlenen sürümün Yazdır sayfası kapanır; yeni sürüm için sayfa açılabilir.
    func testCleanupClosesTheDeletedVersionsPrintSheetSoANewOneCanOpen() async throws {
        try await test.startArchive()
        let deleted = try await importFixture()
        let next = try await importFixture()
        app.channel = FakeChannel()
        app.monitor = Fixture.monitor("IDLE", error: 0)
        let opened = await commands.call(AgentTools.requestPrint, ["version": deleted.id])
        XCTAssertFalse(opened.isError, opened.text)

        _ = try object(await commands.call(AgentTools.cleanup, ["versions": [deleted.id]]))
        XCTAssertNil(control.sendRequest)
        let status = try object(await commands.call(AgentTools.status, [:]))
        XCTAssertNil(status["printDialog"])
        XCTAssertEqual(app.feedback.error, PrintControlModel.deletedVersionText)

        let reply = await commands.call(AgentTools.requestPrint, ["version": next.id])
        XCTAssertFalse(reply.isError, reply.text)
        XCTAssertEqual(control.sendRequest?.version.id, next.id)
    }

    func testPreviewPlatesReturnsEachPlateWithItsImageAndNoPath() async throws {
        try await test.startArchive()
        let version = try await test.importVersion(model: Fixture.file("model.3mf"), sliced: Fixture.file("plate-previews.gcode.3mf"))
        let reply = await commands.call(AgentTools.previewPlates, ["version": version.id])
        XCTAssertFalse(reply.isError, reply.text)
        let plates = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(reply.text.utf8)) as? [[String: Any]])
        XCTAssertEqual(plates.compactMap { $0["number"] as? Int }, [1, 2])
        XCTAssertEqual(Set(plates[1].keys), ["number", "name", "minutes", "grams", "filaments", "image"])
        XCTAssertEqual(plates.compactMap { $0["image"] as? Int }, [0, 1])
        XCTAssertEqual((plates[1]["filaments"] as? [[String: Any]])?.first?["color"] as? String, "#F9A846")
        let images = try XCTUnwrap(reply.images)
        XCTAssertEqual(images.count, 2)
        XCTAssertEqual(Data(base64Encoded: images[0].data)?.prefix(4), Data([137, 80, 78, 71]))
        XCTAssertEqual(images[0].mimeType, "image/png")
        let stored = try await app.archive { try $0.files(version.id) }
        let files = try XCTUnwrap(stored)
        XCTAssertFalse(reply.text.contains(files.sliced.replacingOccurrences(of: "/", with: "\\/")))

        let missing = await commands.call(AgentTools.previewPlates, ["version": "yok"])
        XCTAssertEqual(missing, .failure("Sürüm bulunamadı."))
    }

    func testPreviewToolpathDrawsThePlateAndNamesItsFeatures() async throws {
        try await test.startArchive()
        let version = try await test.importVersion(model: Fixture.file("model.3mf"), sliced: Fixture.file("plate-previews.gcode.3mf"))
        let reply = await commands.call(AgentTools.previewToolpath, ["version": version.id, "plate": 2, "layer": 1])
        let summary = try object(reply)
        XCTAssertEqual(Set(summary.keys), ["plate", "layer", "layers", "height", "segments", "features"])
        XCTAssertEqual(summary["layer"] as? Int, 1)
        XCTAssertEqual(summary["layers"] as? Int, 2)
        XCTAssertEqual(summary["features"] as? [String], ["Destek", "Brim"])
        let image = try XCTUnwrap(reply.images?.first)
        XCTAssertEqual(image.mimeType, "image/jpeg")
        XCTAssertEqual(Data(base64Encoded: image.data)?.prefix(2), Data([0xFF, 0xD8]))

        let empty = await commands.call(AgentTools.previewToolpath, ["version": version.id, "plate": 1])
        XCTAssertEqual(empty, .failure("Plaka 1 yolunda katman yok."))
        let missing = await commands.call(AgentTools.previewToolpath, ["version": version.id])
        XCTAssertEqual(missing, .failure("Plaka numarası (`plate`) gerekir."))
    }

    func testRequestPrintRefusesBusyPrinterWithoutOpeningTheSheet() async throws {
        try await test.startArchive()
        let version = try await importFixture()
        app.channel = FakeChannel()
        app.monitor = Fixture.monitor("RUNNING")
        let reply = await commands.call(AgentTools.requestPrint, ["version": version.id])
        XCTAssertEqual(reply, .failure("Yazıcı boşta değil; çalışan iş bitince gönderin."))
        XCTAssertNil(control.sendRequest)
        XCTAssertTrue(coordinator.routes.isEmpty)
    }

    func testImportVersionNeedsSameJobConfirmationAndCreatesTheProject() async throws {
        try await test.startArchive()
        _ = try test.addFilament(brand: "Porima", material: "PLA", color: "", hex: "")
        let arguments: [String: Any] = ["newProjectTitle": "Kablo Düzenleyici", "modelPath": Fixture.file("model.3mf"),
                                        "slicedPath": Fixture.file("plates.gcode.3mf"), "note": "ajan"]
        let unconfirmed = await commands.call(AgentTools.importVersion, arguments)
        XCTAssertTrue(unconfirmed.isError)
        XCTAssertTrue(app.versions.isEmpty)

        let reply = await commands.call(AgentTools.importVersion, arguments.merging(["sameJob": true]) { $1 })
        let imported = try object(reply)
        XCTAssertEqual(imported["filamentWarnings"] as? [String], ["Plaka 1, yuva 1: Porima PLA için üretici nozul aralığı kayıtlı değil; makaraya girin.",
                                                               "Plaka 1, yuva 1: plaka tipi dosyada okunamadı.",
                                                               "Plaka 1, yuva 1: Porima PLA için üretici tabla aralığı kayıtlı değil; makaraya girin.",
                                                               "Plaka 2, yuva 1: Porima PLA için üretici nozul aralığı kayıtlı değil; makaraya girin.",
                                                               "Plaka 2, yuva 1: plaka tipi dosyada okunamadı.",
                                                               "Plaka 2, yuva 1: Porima PLA için üretici tabla aralığı kayıtlı değil; makaraya girin."])
        let version = try XCTUnwrap(imported["version"] as? [String: Any])
        let project = try XCTUnwrap(version["project"] as? String)
        XCTAssertEqual(app.projectName(project), "Kablo Düzenleyici")
        XCTAssertEqual(version["label"] as? String, "standart · V1")
        XCTAssertEqual(app.versions.map(\.id), [version["id"] as? String])
    }

    /// Dosyadan eklenen sürüm Baskı hazırla sekmesinde kaynağı, projesi ve sürüm adıyla görünür; liste kaynağı döner.
    func testImportedVersionFillsThePreparationForm() async throws {
        try await test.startArchive()
        _ = try test.addFilament(brand: "Porima", material: "PLA", color: "", hex: "")
        let link = "https://makerworld.com/en/models/1375724-dreame"
        let reply = await commands.call(AgentTools.importVersion, ["newProjectTitle": "Toz Kutusu", "modelPath": Fixture.file("model.3mf"),
                                                                   "slicedPath": Fixture.file("plates.gcode.3mf"), "source": link, "sameJob": true])
        let id = try XCTUnwrap((try object(reply)["version"] as? [String: Any])?["id"] as? String)
        XCTAssertEqual(preparation.prepared?.id, id)
        XCTAssertEqual(preparation.modelLink, link)
        XCTAssertEqual(preparation.project, app.versions.first?.project)
        XCTAssertEqual(coordinator.routes.last, .tab(.preparation))
        let listed = await commands.call(AgentTools.listVersions, [:])
        XCTAssertEqual((try XCTUnwrap(JSONSerialization.jsonObject(with: Data(listed.text.utf8)) as? [[String: Any]])).first?["source"] as? String, link)
    }

    /// Bağlantısız yerel 3MF incelenir, tek plaka adıyla seçilir; yanıt plaka özetini taşır, dosya yolu taşımaz.
    func testLocalFilePreparesOnePlateByNameAndReportsItsSummary() async throws {
        try await test.startArchive()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try PreparationProfiles.write(root, [("Porima PLA", "PLA"), ("Porima PETG", "PETG")])
        let pla = try test.addFilament(brand: "Porima", material: "PLA", color: "Siyah", hex: "")
        let petg = try test.addFilament(brand: "Porima", material: "PETG", color: "Mavi", hex: "")
        let service = PreparationService(finder: DownloadedModelFinder(directory: root), resolver: FilamentProfileResolver(directories: [root]))
        let slicer = MockPreparationSlicer(fixture: "single-plate.gcode.3mf")
        let channel = FakeChannel()
        app.channel = channel
        let commands = AgentCommands(app: app, preparation: PreparationViewModel(app: app, control: control, serviceFactory: { service }, slicer: slicer,
                                                                                coordinator: coordinator), control: control, filaments: filaments, coordinator: coordinator)
        let file = Fixture.file("preparation-plates.3mf")

        let inspect = await commands.call(AgentTools.prepareInspect, ["file": file])
        let inspection = try object(inspect)
        XCTAssertEqual(Set(inspection.keys), ["file", "title", "plates", "slots", "settings", "objects", "otherDownloads", "layerStops"])
        let plates = try XCTUnwrap(inspection["plates"] as? [[String: Any]])
        XCTAssertEqual(plates.map { $0["name"] as? String }, ["test", "Smart_govde_01", "Smart_govde_02"])
        XCTAssertEqual(Set(plates[0].keys), ["number", "name"])

        let assignments: [[String: Any]] = [["slot": 1, "filament": pla.id], ["slot": 2, "filament": petg.id]]
        let both = await commands.call(AgentTools.prepareRun, ["project": "test", "assignments": assignments, "plate": 3, "plateName": "Smart_govde_02"])
        XCTAssertEqual(both, .failure("`plate` ya da `plateName`'den yalnız biri verilir."))
        let missing = await commands.call(AgentTools.prepareRun, ["project": "test", "assignments": assignments, "plate": 9])
        XCTAssertEqual(missing, .failure("Kaynakta Plaka 9 yok."))

        let badSlope = await commands.call(AgentTools.prepareRun, ["project": "test", "assignments": assignments, "plate": 3, "settings": ["seamSlope": "diagonal"]])
        XCTAssertEqual(badSlope, .failure("Geçersiz dikiş eğimi değeri: diagonal"))
        let run = await commands.call(AgentTools.prepareRun, ["project": "test", "assignments": assignments, "plateName": "Smart_govde_02", "settings": ["seamSlope": "external"]])
        let prepared = try object(run)
        let processes = await slicer.processes.values
        let process = try XCTUnwrap(processes.last ?? nil)
        let processJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: process)) as? [String: Any])
        XCTAssertEqual(processJSON["seam_slope_type"] as? String, "external")
        XCTAssertEqual(processJSON["override_filament_scarf_seam_setting"] as? String, "1")
        XCTAssertEqual(Set(prepared.keys), ["version", "plates", "filamentWarnings"])
        let plate = try XCTUnwrap((prepared["plates"] as? [[String: Any]])?.first)
        XCTAssertEqual(Set(plate.keys), ["number", "name", "minutes", "grams", "layerHeight", "nozzleTemperatures", "bedType", "bedTemperature", "printerModel"])
        XCTAssertEqual(plate["number"] as? Int, 3)
        XCTAssertEqual(plate["minutes"] as? Int, 230)
        XCTAssertEqual(plate["grams"] as? Double, 80.57)
        XCTAssertEqual(plate["layerHeight"] as? Double, 0.2)
        XCTAssertEqual(plate["bedTemperature"] as? Int, 55)
        XCTAssertEqual(plate["printerModel"] as? String, "N2S")
        XCTAssertEqual(plate["nozzleTemperatures"] as? [[String: Int]], [["slot": 1, "celsius": 230]])
        let sliced = await slicer.plates.values
        XCTAssertEqual(sliced, [3])
        for reply in [inspect, run] {
            XCTAssertFalse(reply.text.contains(root.path.replacingOccurrences(of: "/", with: "\\/")))
            XCTAssertFalse(reply.text.contains("Fixtures"))
        }
        XCTAssertTrue(channel.uploads.isEmpty)
        XCTAssertTrue(channel.commands.isEmpty)
    }

    /// Studio anahtarlı ayarlar katmanına gider: işlem profili, yuvanın filament profili ve plakanın nesneleri; reçetede kalır.
    func testOverridesReachProcessFilamentAndObjectsOfThePlate() async throws {
        try await test.startArchive()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try PreparationProfiles.write(root, [("Porima PLA", "PLA"), ("Porima PETG", "PETG")])
        let pla = try test.addFilament(brand: "Porima", material: "PLA", color: "Siyah", hex: "")
        let petg = try test.addFilament(brand: "Porima", material: "PETG", color: "Mavi", hex: "")
        let service = PreparationService(finder: DownloadedModelFinder(directory: root), resolver: FilamentProfileResolver(directories: [root]))
        let slicer = MockPreparationSlicer(fixture: "single-plate.gcode.3mf")
        let commands = AgentCommands(app: app, preparation: PreparationViewModel(app: app, control: control, serviceFactory: { service }, slicer: slicer,
                                                                                coordinator: coordinator), control: control, filaments: filaments, coordinator: coordinator)
        let source = Fixture.file("preparation-plates.3mf")
        let inspection = try object(await commands.call(AgentTools.prepareInspect, ["file": source]))
        let objects = try XCTUnwrap(inspection["objects"] as? [[String: Any]])
        XCTAssertEqual(objects.first?["id"] as? Int, 1)
        XCTAssertEqual(objects.first?["plates"] as? [Int], [1])
        XCTAssertEqual(objects.first?["settings"] as? [String: String], ["wall_loops": "5"])

        let assignments: [[String: Any]] = [["slot": 1, "filament": pla.id], ["slot": 2, "filament": petg.id]]
        func run(_ overrides: [String: Any]) async -> AgentReply {
            await commands.call(AgentTools.prepareRun, ["project": "test", "assignments": assignments, "overrides": overrides])
        }
        let misplaced = await run(["process": ["nozzle_temperature": 220]])
        XCTAssertTrue(misplaced.isError && misplaced.text.contains("filament ayarı"), misplaced.text)
        let script = await run(["process": ["post_process": "/bin/sh"]])
        XCTAssertEqual(script, .failure("`post_process` ayarı değiştirilemez."))
        let empty = await run(["objects": [["plate": 2, "values": ["wall_loops": 3]]]])
        XCTAssertEqual(empty, .failure("Plaka 2'te nesne yok."))

        let prepared = try object(await run(["process": ["wall_loops": 3],
                                             "filament": [["slot": 1, "values": ["nozzle_temperature": 225]]],
                                             "objects": [["plate": 1, "values": ["wall_loops": 4, "sparse_infill_density": "25%"]], ["object": 1, "values": ["wall_loops": 6]]]]))
        let processes = await slicer.processes.values
        let process = try XCTUnwrap(processes.last ?? nil)
        let processJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: process)) as? [String: Any])
        XCTAssertEqual(processJSON["wall_loops"] as? String, "3")
        let profileRuns = await slicer.profiles.values
        let profiles = try XCTUnwrap(profileRuns.last)
        let first = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: profiles[0])) as? [String: Any])
        let second = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: profiles[1])) as? [String: Any])
        XCTAssertEqual(first["nozzle_temperature"] as? [String], ["225"])
        XCTAssertEqual(second["nozzle_temperature"] as? [String], ["230"])
        let sources = await slicer.sources.values
        let sliced = try XCTUnwrap(sources.last)
        XCTAssertNotEqual(sliced.lastPathComponent, "source.3mf")
        XCTAssertEqual(try ThreeMF.sourceObjects(sliced.path).first?.settings, ["wall_loops": "6", "sparse_infill_density": "25%"])
        XCTAssertEqual(try ThreeMF.sourceObjects(source).first?.settings, ["wall_loops": "5"], "kaynak dosya değişmez")
        let id = try XCTUnwrap((prepared["version"] as? [String: Any])?["id"] as? String)
        let recipe = try XCTUnwrap(app.versions.first { $0.id == id }?.recipe)
        XCTAssertEqual(recipe.overrides?.process, ["wall_loops": "3"])
        XCTAssertEqual(recipe.overrides?.objects, [.init(object: 1, values: ["wall_loops": "6", "sparse_infill_density": "25%"])])
        let versions = await commands.call(AgentTools.listVersions, [:])
        let listed = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(versions.text.utf8)) as? [[String: Any]])
        let listedRecipe = try XCTUnwrap(listed.first { $0["id"] as? String == id }?["recipe"] as? [String: Any])
        XCTAssertEqual((listedRecipe["overrides"] as? [String: Any])?["process"] as? [String: String], ["wall_loops": "3"])
    }

    private func inspectForPreparation() async throws -> (MockPreparationSlicer, [[String: Any]]) {
        try await test.startArchive()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        try PreparationProfiles.write(root, [("Porima PLA", "PLA"), ("Porima PETG", "PETG")])
        let pla = try test.addFilament(brand: "Porima", material: "PLA", color: "Siyah", hex: "")
        let petg = try test.addFilament(brand: "Porima", material: "PETG", color: "Mavi", hex: "")
        let service = PreparationService(finder: DownloadedModelFinder(directory: root), resolver: FilamentProfileResolver(directories: [root]))
        let slicer = MockPreparationSlicer(fixture: "single-plate.gcode.3mf")
        preparation = PreparationViewModel(app: app, control: control, serviceFactory: { service }, slicer: slicer, coordinator: coordinator)
        commands = AgentCommands(app: app, preparation: preparation, control: control, filaments: filaments, coordinator: coordinator)
        _ = try object(await commands.call(AgentTools.prepareInspect, ["file": Fixture.file("preparation-plates.3mf")]))
        let directory = try XCTUnwrap(preparation.source?.directory)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        return (slicer, [["slot": 1, "filament": pla.id], ["slot": 2, "filament": petg.id]])
    }

    func testPreparationTrialReturnsMeasurementsAndLeavesNoFilesOrSettingsForNormalSave() async throws {
        let (slicer, assignments) = try await inspectForPreparation()
        let channel = FakeChannel()
        app.channel = channel
        preparation.settings.wallLoops = 6
        let directory = try XCTUnwrap(preparation.source?.directory)
        let initialFiles = try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
        let projects = try projectFolder("")
        let initialProjects = try FileManager.default.contentsOfDirectory(atPath: projects).sorted()
        let trial = try object(await commands.call(AgentTools.prepareRun, [
            "newProjectTitle": "Destek Denemesi", "assignments": assignments, "plate": 3,
            "dryRun": true, "supportSplitZ": 64, "settings": ["wallLoops": 7],
            "overrides": ["process": ["wall_loops": 8]]
        ]))
        XCTAssertEqual(Set(trial.keys), ["dryRun", "plates", "filamentWarnings", "supportInterface"])
        XCTAssertEqual(trial["dryRun"] as? Bool, true)
        let measurements = try XCTUnwrap(trial["supportInterface"] as? [[String: Any]])
        XCTAssertEqual(measurements.count, 1)
        let measurement = try XCTUnwrap(measurements.first)
        XCTAssertEqual(measurement["plate"] as? Int, 3)
        XCTAssertEqual(measurement["splitZ"] as? Double, 64)
        for key in ["below", "atOrAbove"] {
            let region = try XCTUnwrap(measurement[key] as? [String: Any])
            XCTAssertEqual(region["segments"] as? Int, 0)
            XCTAssertEqual((region["sha256"] as? String)?.count, 64)
        }

        let trialProcesses = await slicer.processes.values
        let trialProcess = try XCTUnwrap(trialProcesses.first ?? nil)
        XCTAssertFalse(FileManager.default.fileExists(atPath: trialProcess.deletingLastPathComponent().path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted(), initialFiles)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: projects).sorted(), initialProjects)
        XCTAssertEqual(app.projects.map(\.id), ["test"])
        XCTAssertTrue(app.versions.isEmpty)
        XCTAssertNil(preparation.prepared)
        XCTAssertTrue(preparation.overrides.isEmpty)
        XCTAssertEqual(preparation.settings.wallLoops, 6)

        let repeated = try object(await commands.call(AgentTools.prepareRun, [
            "project": "test", "assignments": assignments, "plate": 3, "dryRun": true
        ]))
        XCTAssertNil(repeated["supportInterface"])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted(), initialFiles)
        let saved = try object(await commands.call(AgentTools.prepareRun, [
            "project": "test", "assignments": assignments, "plate": 3
        ]))
        XCTAssertEqual(Set(saved.keys), ["version", "plates", "filamentWarnings"])
        let savedVersion = try XCTUnwrap(saved["version"] as? [String: Any])
        let versionID = try XCTUnwrap(savedVersion["id"] as? String)
        XCTAssertEqual(app.versions.map(\.id), [versionID])
        XCTAssertEqual(preparation.prepared?.id, versionID)
        XCTAssertNil(preparation.prepared?.recipe?.overrides)
        XCTAssertEqual(preparation.prepared?.recipe?.settings?.wallLoops, 6)
        let savedProcesses = await slicer.processes.values
        let savedProcess = try XCTUnwrap(savedProcesses.last ?? nil)
        let savedSettings = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: savedProcess)) as? [String: Any])
        XCTAssertEqual(savedSettings["wall_loops"] as? String, "6")
        XCTAssertEqual((trial["plates"] as? [[String: Any]])?.first?["minutes"] as? Int, 230)
        XCTAssertEqual((saved["plates"] as? [[String: Any]])?.first?["minutes"] as? Int, 230)
        XCTAssertEqual(trial["filamentWarnings"] as? [String], saved["filamentWarnings"] as? [String])
        let calls = await slicer.plates.values
        XCTAssertEqual(calls, [3, 3, 3])
        XCTAssertTrue(channel.uploads.isEmpty)
        XCTAssertTrue(channel.commands.isEmpty)
    }

    func testSupportInterfaceMeasurementSeparatesTheBoundaryAndTracksOnlyChangedRegion() {
        let supportInterface = Toolpath.Feature.supportInterface.rawValue
        let start = Toolpath.Point(x: 9000, y: 9000, width: 40, feature: supportInterface | Toolpath.Point.startFlag)
        let end = Toolpath.Point(x: 9100, y: 9000, width: 40, feature: supportInterface)
        let next = Toolpath.Point(x: 9100, y: 9100, width: 40, feature: supportInterface)
        let wall = Toolpath.Point(x: 9000, y: 9100, width: 40, feature: Toolpath.Feature.outerWall.rawValue)
        var points = [start, end, wall, start, end, next, start, end, next, start, end]
        let layers: [Toolpath.Layer] = [
            .init(z: 63, height: 0.2, points: 0..<3),
            .init(z: 64, height: 0.2, points: 3..<6),
            .init(z: 65, height: 0.2, points: 6..<11)
        ]
        let original = Toolpath(points: points, layers: layers, features: [.supportInterface, .outerWall])
        let baseline = SupportInterfaceMeasurement(plate: 1, splitZ: 64, toolpath: original)
        XCTAssertEqual(baseline.below.segments, 1)
        XCTAssertEqual(baseline.below.minZ, 63)
        XCTAssertEqual(baseline.below.maxZ, 63)
        XCTAssertEqual(baseline.atOrAbove.segments, 5)
        XCTAssertEqual(baseline.atOrAbove.minZ, 64)
        XCTAssertEqual(baseline.atOrAbove.maxZ, 65)

        points[1].x += 1
        let revised = Toolpath(points: points, layers: layers, features: original.features)
        let measured = SupportInterfaceMeasurement(plate: 1, splitZ: 64, toolpath: revised)
        XCTAssertEqual(measured.below.segments, baseline.below.segments)
        XCTAssertNotEqual(measured.below.sha256, baseline.below.sha256)
        XCTAssertEqual(measured.atOrAbove.sha256, baseline.atOrAbove.sha256)
    }

    func testPreparationTrialRejectsInvalidDryRunOrSplitBeforeSlicing() async throws {
        let (slicer, assignments) = try await inspectForPreparation()
        let arguments: [String: Any] = ["project": "test", "assignments": assignments, "plate": 3]
        let invalidFlags: [Any] = [1, "true", NSNull()]
        for value in invalidFlags {
            let reply = await commands.call(AgentTools.prepareRun, arguments.merging(["dryRun": value]) { $1 })
            XCTAssertEqual(reply, .failure("dryRun yalnız true veya false olabilir."))
        }
        let invalidSplits: [[String: Any]] = [
            ["supportSplitZ": 64], ["dryRun": false, "supportSplitZ": 64],
            ["dryRun": true, "supportSplitZ": true], ["dryRun": true, "supportSplitZ": "64"],
            ["dryRun": true, "supportSplitZ": 0], ["dryRun": true, "supportSplitZ": -1]
        ]
        for invalid in invalidSplits {
            let reply = await commands.call(AgentTools.prepareRun, arguments.merging(invalid) { $1 })
            XCTAssertEqual(reply, .failure("supportSplitZ yalnız denemede pozitif bir yükseklik olabilir."))
        }
        let calls = await slicer.plates.values
        XCTAssertTrue(calls.isEmpty)
        XCTAssertTrue(app.versions.isEmpty)
    }

    func testPreparationRejectsUnsupportedRegionalOverridesAndCanRetryWithoutThem() async throws {
        let (slicer, assignments) = try await inspectForPreparation()
        let arguments: [String: Any] = ["project": "test", "assignments": assignments, "plate": 3]
        let ranges: [[String: Any]] = [["object": 1, "minZ": 0, "maxZ": 64, "values": ["support_interface_spacing": 0.12]]]
        let modifiers = await commands.call(AgentTools.prepareRun, arguments.merging([
            "dryRun": true, "overrides": ["modifiers": ranges]
        ]) { $1 })
        XCTAssertEqual(modifiers, .failure("`overrides.modifiers` desteklenmiyor."))
        for dryRun in [true, false] {
            let reply = await commands.call(AgentTools.prepareRun, arguments.merging([
                "dryRun": dryRun, "overrides": ["heightRanges": ranges]
            ]) { $1 })
            XCTAssertTrue(reply.isError, reply.text)
            XCTAssertTrue(reply.text.contains("support_interface_spacing"), reply.text)
            XCTAssertTrue(reply.text.contains("yükseklik aralığında"), reply.text)
        }
        let rejectedCalls = await slicer.plates.values
        XCTAssertTrue(rejectedCalls.isEmpty)
        XCTAssertTrue(app.versions.isEmpty)

        let saved = try object(await commands.call(AgentTools.prepareRun, arguments))
        XCTAssertNotNil(saved["version"])
        XCTAssertEqual(app.versions.count, 1)
        XCTAssertNil(preparation.prepared?.recipe?.overrides)
    }

    func testSeamSettingsAreInTheToolSchema() async throws {
        try await test.startArchive()
        let run = AgentTools.definitions.first { $0["name"] as? String == AgentTools.prepareRun }
        let schema = try XCTUnwrap(run?["inputSchema"] as? [String: Any])
        let settings = try XCTUnwrap((schema["properties"] as? [String: Any])?["settings"] as? [String: Any])
        let properties = try XCTUnwrap(settings["properties"] as? [String: Any])
        let slope = try XCTUnwrap(properties["seamSlope"] as? [String: Any])
        XCTAssertEqual(slope["enum"] as? [String], ["none", "external", "all"])
        XCTAssertNotNil(properties["avoidCrossingWalls"])
    }

    func testPrepareRunNeedsAnInspectedFileAndOneProjectTarget() async throws {
        try await test.startArchive()
        let run = await commands.call(AgentTools.prepareRun, ["project": "test", "assignments": [[String: Any]]()])
        XCTAssertEqual(run, .failure("Önce `prepare_inspect` ile dosyayı inceleyin."))
        let inspect = await commands.call(AgentTools.prepareInspect, ["link": "https://makerworld.com/en/models/1", "file": "goreli/yol.3mf"])
        XCTAssertEqual(inspect, .failure("Dosya bulunamadı: yol.3mf"))
        let empty = await commands.call(AgentTools.prepareInspect, [:])
        XCTAssertEqual(empty, .failure("MakerWorld bağlantısı (`link`) ya da 3MF'in yolu (`file`) gerekli."))
    }

    /// docs/memory-bank/filament-settings.md (FS-03, FS-07): profil ve aralık dışı ürün verisi hemen yazılır; aralık değişikliği
    /// kullanıcı onayına sunulur, onaylanınca ürünün bütün makaralarına geçer.
    func testUpdateFilamentWritesTheProfileAndProductAndHoldsTheRangeForApproval() async throws {
        try await test.startArchive()
        let limits = FilamentLimits(nozzleMin: 230, nozzleMax: 260, bedMin: 0, bedMax: 60)
        let first = try test.addFilament(brand: "Porima", material: "Silk PLA", color: "beyaz", hex: "FFFFFF", profile: "GFL96", limits: limits)
        let second = try test.addFilament(brand: "Porima", material: "Silk PLA", color: "beyaz", hex: "FFFFFF", profile: "GFL99", limits: limits)

        let reply = await commands.call(AgentTools.updateFilament, ["filament": second.id, "profile": "GFL96",
                                                                    "product": ["nozzle": [220, 250], "drying": "55 °C, 8 sa",
                                                                                "sources": ["https://porima3d.com/products/porima-eco-silk-pla-filament"]]])
        XCTAssertFalse(reply.isError, reply.text)
        XCTAssertTrue(reply.text.contains("onayı bekliyor"), reply.text)
        XCTAssertEqual(app.filaments.first { $0.id == second.id }?.profile, "GFL96")
        for spool in app.filaments { XCTAssertEqual(spool.limits, limits, "onaydan önce aralık değişmez") }
        let product = try XCTUnwrap(app.filamentProducts.first)
        XCTAssertEqual(product.drying, "55 °C, 8 sa")
        XCTAssertEqual(product.sources, ["https://porima3d.com/products/porima-eco-silk-pla-filament"])
        let proposal = try XCTUnwrap(filaments.proposal)
        XCTAssertEqual(proposal.product.limits.nozzle, 220...250)
        XCTAssertEqual(coordinator.routes.last, .tab(.filaments))

        await filaments.confirmProposal(proposal)
        XCTAssertNil(filaments.proposal)
        for spool in app.filaments { XCTAssertEqual(spool.limits, FilamentLimits(nozzleMin: 220, nozzleMax: 250, bedMin: 0, bedMax: 60)) }
        XCTAssertEqual(first.id, app.filaments.first { $0.id == first.id }?.id)
    }

    /// docs/memory-bank/filament-products.md (FG-02): yeni makara yeni kimliktir; ad, profil, aralık ve renk kodu var olan ürün ve renkten gelir.
    func testAddFilamentTakesTheProductAndColorOfExistingSpoolsUnderANewID() async throws {
        try await test.startArchive()
        let limits = FilamentLimits(nozzleMin: 230, nozzleMax: 250, bedMin: 70, bedMax: 80)
        let old = try test.addFilament(brand: "Porima", material: "PETG", color: "Beyaz", hex: "FFFFFF", profile: "GFL99", status: .empty, limits: limits)

        let reply = await commands.call(AgentTools.addFilament, ["brand": "porima", "material": "petg", "color": "beyaz"])
        let added = try XCTUnwrap(try object(reply)["filament"] as? [String: Any])
        XCTAssertNil(try object(reply)["notice"])
        let spool = try XCTUnwrap(app.filaments.first { $0.id == added["id"] as? String })
        XCTAssertNotEqual(spool.id, old.id)
        XCTAssertEqual([spool.brand, spool.material, spool.color, spool.hex, spool.profile], ["Porima", "PETG", "Beyaz", "FFFFFF", "GFL99"])
        XCTAssertEqual(spool.status, .available)
        XCTAssertEqual(spool.remaining, Filament.netGrams)
        XCTAssertEqual(spool.limits, limits)
        XCTAssertEqual(app.filaments.first { $0.id == old.id }?.status, .empty)
        XCTAssertNil(filaments.proposal)
    }

    private let porimaPage = """
    <h1>Porima TPU Flex 98A Filament</h1>
    <h3>Yazdırma Sıcaklığı</h3>
    <p class="porima-fi-icon-value" style="color: #ffffff;">230-260 °C</p>
    <h3>Tabla Sıcaklığı</h3>
    <p class="porima-fi-icon-value">40-60 °C</p>
    """

    private var flexProduct: [String: Any] {
        ["nozzle": [230, 260], "bed": [40, 60], "sources": [PorimaTemperatures.source]]
    }

    func testOnlyVerifiedMissingLimitsSkipBothSocketPrompts() async throws {
        try await test.startArchive()
        let spool = try test.addFilament(brand: "Porima", material: "TPU Flex 98A", color: "Natural", hex: "", profile: "GFU99")
        var product = FilamentProduct(brand: spool.brand, material: spool.material, limits: FilamentLimits())
        product.sources = [PorimaTemperatures.source]
        test.store.put([product])
        let directory = "/tmp/atolyem-" + UUID().uuidString.prefix(8)
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let path = directory + "/agent.sock"
        var prompts: [Bool] = []
        let editor = AgentFilaments(app: app, filaments: filaments, coordinator: coordinator, manufacturerPage: { self.porimaPage })
        let host = AgentHost(defaults: test.defaults, feedback: app.feedback, path: path, filamentEditor: editor,
                             prompt: { _, _, sensitive, _ in prompts.append(sensitive); return !sensitive }) { _ in
            XCTFail("Genel yazım yolu çağrıldı")
            return Data()
        }
        host.start()
        host.setEnabled(true)
        defer { host.stop() }
        func send(_ arguments: [String: Any]) async -> AgentReply {
            await Task.detached { AgentBridge.forward("update_filament", arguments, path: path) }.value
        }
        let limits = ["nozzle": [230, 260], "bed": [40, 60]]
        for extra in [["filament": spool.id, "product": limits, "profile": "GFL99"] as [String: Any],
                      ["filament": spool.id, "product": flexProduct],
                      ["filament": "unknown", "product": limits]] {
            prompts.removeAll()
            let result = await send(extra)
            XCTAssertTrue(result.isError)
            XCTAssertEqual(prompts, [false, true])
        }
        prompts.removeAll()
        let mismatch = await send(["filament": spool.id, "product": ["nozzle": [230, 270], "bed": [40, 60]]])
        XCTAssertTrue(mismatch.isError)
        XCTAssertTrue(prompts.isEmpty)
        XCTAssertTrue(app.filaments.first?.limits.isEmpty == true)
        let result = await send(["filament": spool.id, "product": limits])
        XCTAssertFalse(result.isError, result.text)
        XCTAssertTrue(prompts.isEmpty)
        XCTAssertNil(filaments.proposal)
        XCTAssertEqual(app.filaments.map(\.id), [spool.id])
        XCTAssertEqual(app.filaments.first?.limits, FilamentLimits(nozzleMin: 230, nozzleMax: 260, bedMin: 40, bedMax: 60))
        let conflict = await send(["filament": spool.id, "product": ["nozzle": [220, 270]]])
        XCTAssertTrue(conflict.isError)
        XCTAssertEqual(prompts, [false, true])
        XCTAssertEqual(app.filaments.first?.limits.nozzle, 230...260)
    }

    func testVerifiedFlexFillsExistingSpoolWithoutDuplication() async throws {
        try await test.startArchive()
        let spool = try test.addFilament(brand: "Porima", material: "TPU Flex 98A", color: "Natural", hex: "", profile: "GFU99")
        let agent = AgentFilaments(app: app, filaments: filaments, coordinator: coordinator, manufacturerPage: { self.porimaPage })
        _ = try await agent.update(["filament": spool.id, "product": flexProduct])
        XCTAssertNil(filaments.proposal)
        XCTAssertEqual(app.filaments.map(\.id), [spool.id])
        XCTAssertEqual(app.filaments.first?.limits, FilamentLimits(nozzleMin: 230, nozzleMax: 260, bedMin: 40, bedMax: 60))
    }

    func testVerifiedNewFlexAndConflictingRange() async throws {
        try await test.startArchive()
        var agent = AgentFilaments(app: app, filaments: filaments, coordinator: coordinator, manufacturerPage: { self.porimaPage })
        _ = try await agent.add(["brand": "Porima", "material": "TPU Flex 98A", "color": "Natural", "profile": "GFU99", "product": flexProduct])
        let spool = try XCTUnwrap(app.filaments.first)
        XCTAssertNil(filaments.proposal)
        XCTAssertEqual(spool.limits.nozzle, 230...260)
        agent.manufacturerPage = { self.porimaPage.replacingOccurrences(of: "260", with: "270") }
        _ = try await agent.update(["filament": spool.id, "product": ["nozzle": [230, 270]]])
        XCTAssertNotNil(filaments.proposal)
        XCTAssertEqual(app.filaments.first?.limits.nozzle, 230...260)
    }

    func testSourceAloneCannotAuthorizeFlex() async throws {
        try await test.startArchive()
        let spool = try test.addFilament(brand: "Porima", material: "TPU Flex 98A", color: "Natural", hex: "", profile: "GFU99")
        for page in ["", porimaPage + porimaPage, porimaPage.replacingOccurrences(of: "260", with: "250"),
                     porimaPage.replacingOccurrences(of: "98A", with: "95A")] {
            let agent = AgentFilaments(app: app, filaments: filaments, coordinator: coordinator, manufacturerPage: { page })
            _ = try await agent.update(["filament": spool.id, "product": flexProduct])
            XCTAssertNotNil(filaments.proposal)
            XCTAssertTrue(app.filaments.first?.limits.isEmpty == true)
            filaments.cancelProposal()
        }
    }

    func testVerifiedRangeStillRequiresA1BedCompatibility() {
        let page = porimaPage.replacingOccurrences(of: "40-60", with: "40-110")
        let limits = FilamentLimits(nozzleMin: 230, nozzleMax: 260, bedMin: 40, bedMax: 110)
        XCTAssertFalse(PorimaTemperatures.matches(limits, html: page))
    }

    /// FS-07: yeni ürünün aralığı onaya sunulur; makara ve aralık dışı ürün verisi hemen yazılır.
    func testAddFilamentOfANewProductHoldsTheRangeForApproval() async throws {
        try await test.startArchive()
        let reply = await commands.call(AgentTools.addFilament, ["brand": "Porima", "material": "PETG", "color": "Beyaz", "hex": "FFFFFF", "profile": "GFL99",
                                                                 "product": ["nozzle": [230, 250], "bed": [70, 80], "drying": "65 °C, 6 sa"]])
        XCTAssertTrue((try object(reply)["notice"] as? String)?.contains("onayı bekliyor") == true, reply.text)
        let spool = try XCTUnwrap(app.filaments.first)
        XCTAssertEqual([spool.brand, spool.material, spool.color, spool.profile], ["Porima", "PETG", "Beyaz", "GFL99"])
        XCTAssertTrue(spool.limits.isEmpty, "onaydan önce aralık yazılmaz")
        XCTAssertEqual(app.filamentProducts.first?.drying, "65 °C, 6 sa")
        let proposal = try XCTUnwrap(filaments.proposal)
        XCTAssertEqual(proposal.product.limits, FilamentLimits(nozzleMin: 230, nozzleMax: 250, bedMin: 70, bedMax: 80))
        XCTAssertEqual(coordinator.routes.last, .tab(.filaments))

        await filaments.confirmProposal(proposal)
        XCTAssertEqual(app.filaments.first?.limits, proposal.product.limits)
    }

    /// Eksik alanlı, profilsiz yeni ürün ya da A1 tavanını aşan aralıkla makara yazılmaz.
    func testAddFilamentRefusesMissingFieldsAndWritesNothing() async throws {
        try await test.startArchive()
        let color = await commands.call(AgentTools.addFilament, ["brand": "Porima", "material": "PETG", "color": " "])
        XCTAssertEqual(color, .failure("`brand`, `material` ve `color` gerekli."))
        let profile = await commands.call(AgentTools.addFilament, ["brand": "Porima", "material": "PETG", "color": "Beyaz"])
        XCTAssertEqual(profile, .failure("Studio profili (`profile`) gerekli: bu marka ve malzemenin makaralarında tek bir profil kayıtlı değil."))
        let ceiling = await commands.call(AgentTools.addFilament, ["brand": "Porima", "material": "PETG", "color": "Beyaz", "profile": "GFL99",
                                                                   "product": ["nozzle": [230, FilamentLimits.a1NozzleCeiling + 1]]])
        XCTAssertTrue(ceiling.isError)
        XCTAssertTrue(app.filaments.isEmpty)
        XCTAssertTrue(app.filamentProducts.isEmpty)
        XCTAssertNil(filaments.proposal)
    }

    /// FS-07: A1'in nozul tavanını aşan aralık onaya bile sunulmaz.
    func testUpdateFilamentRefusesARangeAboveTheA1Ceiling() async throws {
        try await test.startArchive()
        let limits = FilamentLimits(nozzleMin: 210, nozzleMax: 240, bedMin: 0, bedMax: 60)
        let spool = try test.addFilament(brand: "Porima", material: "PLA", color: "beyaz", hex: "FFFFFF", profile: "GFL99", limits: limits)
        let reply = await commands.call(AgentTools.updateFilament, ["filament": spool.id, "product": ["nozzle": [210, FilamentLimits.a1NozzleCeiling + 1]]])
        XCTAssertTrue(reply.isError)
        XCTAssertNil(filaments.proposal)
        XCTAssertEqual(app.filaments.first?.limits, limits)
    }

    /// Kit FI-02: kullanılmış makaranın profili değişmez; hatalı aralık yazılmaz.
    func testUpdateFilamentRefusesAUsedSpoolProfileAndAnInvalidRange() async throws {
        try await test.startArchive()
        let spool = try test.addFilament(brand: "Porima", material: "PLA", color: "Mavi", hex: "0000FF", profile: "GFL99")
        test.put(jobs: [PrintJob(id: "j1", state: "FINISH", started: "", link_evidence: "unmatched",
                                 filaments: [JobFilament(filament_id: spool.id, plate: 1, color: "Mavi", result: "available")])])

        let profile = await commands.call(AgentTools.updateFilament, ["filament": spool.id, "profile": "GFL96"])
        XCTAssertEqual(profile, .failure("Kullanılmış veya gönderimi bekleyen makaranın ürün kimliği değiştirilemez; yeni makara ekleyin."))
        let range = await commands.call(AgentTools.updateFilament, ["filament": spool.id, "product": ["nozzle": [250, 220]]])
        XCTAssertTrue(range.isError)
        let empty = await commands.call(AgentTools.updateFilament, ["filament": spool.id])
        XCTAssertEqual(empty, .failure("Değişecek alan yok; `profile` ya da `product` verilir."))
        XCTAssertEqual(app.filaments.first?.profile, "GFL99")
        XCTAssertTrue(app.filamentProducts.isEmpty)
    }

    private func trashCount() async throws -> Int { try await app.archive { try $0.trashEntries().count } }

    /// Kit PB-10: ajan basılmamış sürümü ve boş projeyi sormadan tek çağrıda siler; kayıt yazımı düşerse dosyalar yerinde kalır.
    func testCleanupRemovesDraftsWithoutConfirmation() async throws {
        try await test.startArchive()
        let version = try await importFixture()
        test.store.put([Project(id: "bos", name: "Boş", status: "accepted")])
        _ = try await app.archive { try $0.createProject(id: "bos", title: "Boş") }
        let stored = try await app.archive { try $0.files(version.id) }
        let path = try XCTUnwrap(stored).sliced
        let arguments: [String: Any] = ["versions": [version.id], "projects": ["bos"]]

        test.store.error = AppFailure(message: "İzin yok")
        let failed = await commands.call(AgentTools.cleanup, arguments)
        XCTAssertTrue(failed.isError)
        XCTAssertTrue(FileManager.default.fileExists(atPath: path), "kayıt yazılamayınca dosya geri konur")
        XCTAssertTrue(FileManager.default.fileExists(atPath: try projectFolder("bos/manifest.yaml")))
        let afterFailure = try await trashCount()
        XCTAssertEqual(afterFailure, 0)

        test.store.error = nil
        let reply = try object(await commands.call(AgentTools.cleanup, arguments))
        XCTAssertEqual(reply["versions"] as? [String], [version.id])
        XCTAssertEqual(reply["projects"] as? [String], ["bos"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: try projectFolder("bos")))
        XCTAssertFalse(app.versions.contains { $0.id == version.id })
        XCTAssertFalse(app.projects.contains { $0.id == "bos" })
        XCTAssertNil(test.store.documents[Project.collection]?["bos"])
        XCTAssertEqual(app.data.cleanups.map(\.id), [reply["id"] as? String])
        XCTAssertNotNil(test.store.documents[Cleanup.collection]?[try XCTUnwrap(reply["id"] as? String)])
        XCTAssertTrue(coordinator.routes.isEmpty, "onay ekranı açılmaz")
        let afterCleanup = try await trashCount()
        XCTAssertEqual(afterCleanup, 1)
    }

    /// Kit PB-10: gönderilmiş sürüm varsa hiçbiri silinmez; bilinmeyen kimlik de reddedilir.
    func testCleanupRefusesPrintedVersion() async throws {
        try await test.startArchive()
        let version = try await importFixture()
        test.put(jobs: [PrintJob(id: "j1", version_id: version.id, project: "test", variant: "standart", number: 1, state: "FINISH",
                                 started: "2026-01-01T00:00:00Z", link_evidence: "sent")])
        test.store.put([Project(id: "bos", name: "Boş", status: "accepted")])
        let stored = try await app.archive { try $0.files(version.id) }
        let path = try XCTUnwrap(stored).sliced

        let printed = await commands.call(AgentTools.cleanup, ["versions": [version.id], "projects": ["bos"]])
        XCTAssertTrue(printed.isError)
        let unknown = await commands.call(AgentTools.cleanup, ["versions": ["yok"]])
        XCTAssertTrue(unknown.isError)
        let empty = await commands.call(AgentTools.cleanup, [:])
        XCTAssertTrue(empty.isError)
        XCTAssertTrue(app.versions.contains { $0.id == version.id })
        XCTAssertTrue(app.projects.contains { $0.id == "bos" })
        XCTAssertTrue(FileManager.default.fileExists(atPath: path))
        XCTAssertTrue(app.data.cleanups.isEmpty)
        let trash = try await trashCount()
        XCTAssertEqual(trash, 0)
    }

    private func projectFolder(_ id: String) throws -> String { try XCTUnwrap(app.root) + "/projects/" + id }

    /// Kit PB-09: var olan projenin adıyla yeni proje açılmaz; ajan `project` ile o kimliği vermeye yönlendirilir.
    func testNewProjectTitleMatchingAnExistingProjectIsRejected() async throws {
        try await test.startArchive()
        let reply = await commands.call(AgentTools.importVersion, ["newProjectTitle": "Test", "modelPath": Fixture.file("model.3mf"),
                                                                   "slicedPath": Fixture.file("plates.gcode.3mf"), "sameJob": true])
        XCTAssertTrue(reply.isError)
        XCTAssertTrue(reply.text.contains("(test)") && reply.text.contains("`project`"), reply.text)
        XCTAssertEqual(app.projects.map(\.id), ["test"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: try projectFolder("test_2")))
        XCTAssertTrue(app.versions.isEmpty)
    }

    /// Kit PB-09: kayıt yazımı düşerse yeni proje arşivde de kalmaz; aynı adla yeniden denemek `_2` açmaz.
    func testFailedRecordWriteLeavesNoNewProject() async throws {
        try await test.startArchive()
        _ = try test.addFilament(brand: "Porima", material: "PLA", color: "", hex: "")
        let arguments: [String: Any] = ["newProjectTitle": "Toz Kutusu", "modelPath": Fixture.file("model.3mf"),
                                        "slicedPath": Fixture.file("plates.gcode.3mf"), "sameJob": true]
        test.store.error = AppFailure(message: "İzin yok")
        let failed = await commands.call(AgentTools.importVersion, arguments)
        XCTAssertTrue(failed.isError)
        XCTAssertFalse(FileManager.default.fileExists(atPath: try projectFolder("toz_kutusu")))
        XCTAssertEqual(app.projects.map(\.id), ["test"])

        test.store.error = nil
        let retried = await commands.call(AgentTools.importVersion, arguments)
        XCTAssertEqual((try object(retried)["version"] as? [String: Any])?["project"] as? String, "toz_kutusu")
        XCTAssertFalse(FileManager.default.fileExists(atPath: try projectFolder("toz_kutusu_2")))
    }
}
