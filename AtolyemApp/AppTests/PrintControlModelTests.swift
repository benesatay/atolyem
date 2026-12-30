import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class PrintControlModelTests: XCTestCase {
    private let serial = "TESTSERIAL01"
    private var test: TestApp!
    private var app: AppModel!
    private var coordinator: FakeCoordinator!
    private var control: PrintControlModel!
    private var channel: FakeChannel!

    override func setUp() async throws {
        test = TestApp()
        app = test.model
        coordinator = FakeCoordinator()
        app.coordinator = coordinator
        control = PrintControlModel(app: app, coordinator: coordinator)
        channel = FakeChannel()
        app.channel = channel
        app.connectedSerial = serial
    }

    override func tearDown() async throws {
        test.tearDown()
    }

    private func startArchive() async throws {
        try await test.startArchive()
    }

    private func archiveVersion() async throws -> ArchiveVersion {
        try await startArchive()
        return try await test.importVersion(model: Fixture.file("model.3mf"), sliced: Fixture.file("plates.gcode.3mf"))
    }

    private func slicedPath(_ version: ArchiveVersion) async throws -> String {
        let files = try await app.archive { try $0.files(version.id) }
        return try XCTUnwrap(files).sliced
    }

    func testSendNeedsConnectedFreshIdleErrorFreePrinter() {
        XCTAssertEqual(control.sendBlocker, "Yazıcı bağlı değil.")
        app.monitor = Fixture.monitor("IDLE", stale: true)
        XCTAssertEqual(control.sendBlocker, "Yazıcıdan güncel durum bekleniyor.")
        app.monitor = Fixture.monitor("RUNNING")
        XCTAssertEqual(control.sendBlocker, "Yazıcı boşta değil; çalışan iş bitince gönderin.")
        app.monitor = Fixture.monitor(nil)
        XCTAssertFalse(control.canSend)
        app.monitor = Fixture.monitor("FAILED", error: 50348045)
        XCTAssertEqual(control.sendBlocker, "Yazıcıda aktif bir hata var; önce yazıcıda giderin.")
        app.monitor = Fixture.monitor("FAILED", error: PrinterReport.userCancelledError)
        XCTAssertNil(control.sendBlocker)
        for state in ["IDLE", "FINISH", "FAILED"] {
            app.monitor = Fixture.monitor(state, error: 0)
            XCTAssertTrue(control.canSend, state)
        }
        app.channel = nil
        XCTAssertFalse(control.canSend)
    }

    func testSendSheetShowsThePlatesAndSelectsOnlyAPlateOfTheFile() async throws {
        let version = try await archiveVersion()
        app.monitor = Fixture.monitor("IDLE", error: 0)
        await control.requestSend(version)
        let plates = try XCTUnwrap(control.plates)
        let gallery = plates.gallery
        XCTAssertEqual(gallery.id, version.id)
        await gallery.load()
        XCTAssertEqual(gallery.plates.map(\.number), [1, 2])
        control.selectPlate(2)
        XCTAssertEqual(control.plate, 2)
        control.selectPlate(9)
        XCTAssertEqual(control.plate, 2)
        let preview = plates.toolpath
        XCTAssertNil(preview.plate, "G-code kullanıcı önizlemeyi açana kadar okunmaz")
        plates.showToolpath()
        XCTAssertTrue(plates.showsToolpath)
        XCTAssertEqual(preview.plate, 2)
        control.selectPlate(1)
        XCTAssertEqual(preview.plate, 1)
        control.cancelSend()
        XCTAssertNil(control.plates)
    }

    func testParseRetryNeedsSeparateAcknowledgement() async throws {
        let version = try await archiveVersion()
        app.monitor = Fixture.monitor("FAILED", error: PrinterReport.fileParseError)
        await control.requestSend(version)
        try await confirmReadiness()
        XCTAssertFalse(control.readinessConfirmed)
        await control.confirmSend()
        XCTAssertTrue(channel.uploads.isEmpty)
        control.fileRetryAcknowledged = true
        await control.confirmSend()
        XCTAssertEqual(channel.commands.count, 1)
    }

    func testCorruptRemoteFileNeverStartsPrintAndReleasesReservation() async throws {
        let version = try await archiveVersion()
        app.monitor = Fixture.monitor("IDLE")
        await control.requestSend(version)
        try await confirmReadiness()
        channel.downloadSource = Fixture.file("model.3mf")
        await control.confirmSend()
        XCTAssertTrue(channel.commands.isEmpty)
        XCTAssertTrue(control.sendFailure?.contains("eksik veya farklı") == true)
        let serial = serial
        let pending = try await app.archive { try $0.setting("sent:" + serial) }
        XCTAssertTrue(pending.isEmpty)
    }

    func testExplicitCommandRejectionReleasesReservation() async throws {
        let version = try await archiveVersion()
        app.monitor = Fixture.monitor("IDLE")
        await control.requestSend(version)
        try await confirmReadiness()
        channel.sendError = PrinterError.commandRejected
        await control.confirmSend()
        let serial = serial
        let pending = try await app.archive { try $0.setting("sent:" + serial) }
        XCTAssertTrue(pending.isEmpty)
        XCTAssertNotNil(control.sendFailure)
    }

    func testStoredFileDiagnosticReadsOnly() async throws {
        let version = try await archiveVersion()
        app.monitor = Fixture.monitor("FAILED", error: PrinterReport.fileParseError)
        channel.downloadSource = try await slicedPath(version)
        let result = await control.verifyStoredFile(version)
        XCTAssertTrue(result?.contains("Aynı") == true)
        XCTAssertEqual(channel.downloads, [["/" + version.printerFileName]])
        XCTAssertTrue(channel.uploads.isEmpty)
        XCTAssertTrue(channel.commands.isEmpty)
    }

    func testBlockedSendShowsErrorWithoutTouchingArchiveOrPrinter() async {
        await control.requestSend(Fixture.version(id: "v1", final: 0))
        XCTAssertNil(control.sendRequest)
        XCTAssertTrue(coordinator.routes.isEmpty)
        XCTAssertEqual(app.feedback.error, "Yazıcı bağlı değil.")
        XCTAssertTrue(channel.uploads.isEmpty)
        XCTAssertTrue(channel.commands.isEmpty)
    }

    private func confirmReadiness() async throws {
        let spool = try test.addFilament(brand: "Porima", material: "PLA", color: "Siyah", hex: "000000")
        // Envanter onay ekranı açılırken yüklenir.
        if let version = control.sendRequest?.version { await control.requestSend(version) }
        control.selectedFilamentIDs = [spool.id]
        control.bedReady = true
        control.filamentReady = true
    }

    func testConfirmedSendUploadsVerifiedFileAndStartsSelectedPlate() async throws {
        let version = try await archiveVersion()
        app.monitor = Fixture.monitor("IDLE")
        await control.requestSend(version)
        let request = try XCTUnwrap(control.sendRequest)
        XCTAssertEqual(request.plates.map(\.number), [1, 2])
        XCTAssertEqual(coordinator.routes, [.sheet(.sendToPrinter(request))])
        XCTAssertEqual(control.plate, 1)
        XCTAssertTrue(channel.uploads.isEmpty)
        control.plate = 2
        XCTAssertEqual(control.selectedPlate?.seconds, 3127)

        try await confirmReadiness()
        control.plate = 2
        control.selectedFilamentIDs = [try XCTUnwrap(app.filaments.first).id]
        control.filamentReady = true
        await control.confirmSend()
        XCTAssertNil(control.sendRequest)
        XCTAssertNil(control.sendFailure)
        let sliced = try await slicedPath(version)
        XCTAssertEqual(channel.uploads.map(\.path), [sliced])
        XCTAssertEqual(channel.uploads.map(\.name), [version.printerFileName])
        XCTAssertEqual(channel.commands, [.projectFile(fileName: version.printerFileName, plate: 2)])
        XCTAssertEqual(coordinator.dismissals, 1)
        XCTAssertEqual(app.feedback.toast?.text, "Baskı gönderildi")
        let sent = try XCTUnwrap(app.jobs.first { $0.state == PrintJob.sentState })
        XCTAssertEqual(sent.version_id, version.id)
        XCTAssertEqual(sent.filamentIDs, [try XCTUnwrap(app.filaments.first).id])
        XCTAssertEqual(app.filaments.first?.status, .pending)
    }

    /// Bütün tablaları başka bir sürümden basılmış iş; parçaları dosyadakilerden farklı.
    private func completedBuild(project: String, extra: [PrintJob] = []) {
        let plates = [BuildPlate(number: 1, name: "", parts: "eski1"), BuildPlate(number: 2, name: "", parts: "eski2")]
        test.store.put([PrintBuild(id: "b", project: project, created: "2026-10-01", plates: plates)])
        test.put(jobs: [1, 2].map { (number: Int) in
            PrintJob(id: "eski\(number)", version_id: "eski", state: "FINISH", started: "2026-10-0\(number)", ended: "2026-10-0\(number)",
                     link_evidence: "printer_file", build_id: "b", build_plate: number, plate_parts: "eski\(number)")
        } + extra)
        XCTAssertEqual(app.data.builds.map { BuildRules.progress($0, jobs: app.data.jobs).isComplete }, [true], "iş bitmiş olmalı")
    }

    private func confirmSpool(_ spool: Filament) {
        control.selectedFilamentIDs = [spool.id]
        control.bedReady = true
        control.filamentReady = true
    }

    /// Biten iş varken onay iş sormaz; işin bütün tablalarını taşıyan yeni sürüm yeni kopya açar (PB-01).
    func testCompletedBuildIsNotAskedAndNewVersionStartsNewCopy() async throws {
        let version = try await archiveVersion()
        app.monitor = Fixture.monitor("IDLE")
        let spool = try test.addFilament(brand: "Porima", material: "PLA", color: "Siyah", hex: "000000")
        completedBuild(project: version.project)
        await control.requestSend(version)
        XCTAssertNil(try XCTUnwrap(control.sendRequest).reprint, "onay iş sormaz, yeniden baskı değildir")
        confirmSpool(spool)
        await control.confirmSend()
        XCTAssertNil(control.sendFailure)
        let sent = try XCTUnwrap(app.jobs.first { $0.state == PrintJob.sentState })
        XCTAssertNotNil(sent.build_id)
        XCTAssertNotEqual(sent.build_id, "b", "biten işten sonra yeni sürüm yeni kopya açar")
    }

    /// İş ekranında tablanın satırından yeniden baskı tablanın son sürümü ve plakasıyla o işe gider; dosyası olmayan tabla basılamaz.
    func testBuildRowReprintSendsThatPlateIntoThatBuild() async throws {
        let version = try await archiveVersion()
        app.monitor = Fixture.monitor("IDLE")
        let spool = try test.addFilament(brand: "Porima", material: "PLA", color: "Siyah", hex: "000000")
        completedBuild(project: version.project, extra: [
            PrintJob(id: "son", version_id: version.id, state: "FINISH", started: "2026-10-03", ended: "2026-10-03", link_evidence: "printer_file",
                     filaments: [JobFilament(filament_id: spool.id, plate: 2)], build_id: "b", build_plate: 2, plate_parts: "eski2"),
        ])
        let model = BuildViewModel(buildID: "b", app: app, control: control)
        XCTAssertNil(model.reprintVersion(try XCTUnwrap(model.plates.first)), "dosyası bu makinede olmayan sürümün tablası buradan basılmaz")
        let row = try XCTUnwrap(model.plates.last)
        XCTAssertEqual(model.reprintVersion(row)?.id, version.id)
        await model.reprint(row)
        let request = try XCTUnwrap(control.sendRequest)
        XCTAssertEqual(request.reprint, PrintControlModel.Reprint(buildID: "b", plateTitle: "Tabla 2", slicePlate: 2))
        XCTAssertEqual(coordinator.routes.last, .sheet(.sendToPrinter(request)))
        XCTAssertEqual(control.plate, 2)
        confirmSpool(spool)
        await control.confirmSend()
        XCTAssertNil(control.sendFailure)
        XCTAssertEqual(channel.commands, [.projectFile(fileName: version.printerFileName, plate: 2)])
        XCTAssertEqual(app.jobs.first { $0.state == PrintJob.sentState }?.build_id, "b")
    }

    func testReadinessAndSpoolSelectionAreRequiredBeforeAnyUpload() async throws {
        let version = try await archiveVersion()
        app.monitor = Fixture.monitor("IDLE")
        await control.requestSend(version)
        await control.confirmSend()
        XCTAssertTrue(channel.uploads.isEmpty)
        XCTAssertTrue(channel.commands.isEmpty)
        XCTAssertNotNil(control.sendFailure)
        try await confirmReadiness()
        control.plate = 2
        XCTAssertFalse(control.filamentReady)
        XCTAssertTrue(control.selectedFilamentIDs.isEmpty)
        await control.confirmSend()
        XCTAssertTrue(channel.uploads.isEmpty)
    }

    func testAgentCannotCloseDuringTransferOrAfterSendHasStarted() async throws {
        let version = try await archiveVersion()
        app.monitor = Fixture.monitor("IDLE")
        channel.sendError = PrinterError.commandRejected
        let control = try XCTUnwrap(control)
        let coordinator = try XCTUnwrap(coordinator)
        await control.requestSend(version)
        try await confirmReadiness()
        channel.onUpload = { [weak control, weak coordinator] in
            guard let control, let coordinator else { return XCTFail("Testin gönderim akışı kapandı.") }
            await MainActor.run {
                XCTAssertTrue(control.working)
                do {
                    try control.closePendingSend(versionID: version.id)
                    XCTFail("Etkin aktarımda Yazdır sayfası kapanmamalı.")
                } catch {
                    XCTAssertEqual(control.sendRequest?.version.id, version.id)
                    XCTAssertEqual(coordinator.dismissals, 0)
                }
            }
        }

        await control.confirmSend()
        XCTAssertEqual(channel.uploads.count, 1)
        XCTAssertFalse(control.working)
        XCTAssertNotNil(control.sendFailure)
        XCTAssertThrowsError(try control.closePendingSend(versionID: version.id))
        XCTAssertEqual(coordinator.dismissals, 0)
        control.cancelSend()
        XCTAssertNil(control.sendRequest)
        XCTAssertEqual(coordinator.dismissals, 1)
    }

    func testFailedUploadKeepsSheetOpenAndClearsSendRecord() async throws {
        let version = try await archiveVersion()
        app.monitor = Fixture.monitor("FINISH")
        channel.uploadError = PrinterError.transferFailed(code: 550)
        await control.requestSend(version)
        try await confirmReadiness()
        await control.confirmSend()
        XCTAssertNotNil(control.sendRequest)
        XCTAssertEqual(coordinator.dismissals, 0)
        XCTAssertEqual(control.sendFailure, PrinterError.transferFailed(code: 550).errorDescription)
        XCTAssertTrue(channel.commands.isEmpty)
        let serial = serial
        let record = try await app.archive { try $0.setting("sent:" + serial) }
        XCTAssertEqual(record, "")
        control.cancelSend()
        XCTAssertNil(control.sendRequest)
        XCTAssertEqual(coordinator.dismissals, 1)
        control.cancelSend()
        XCTAssertEqual(coordinator.dismissals, 1)
    }

    func testTamperedFileIsNotOffered() async throws {
        let version = try await archiveVersion()
        app.monitor = Fixture.monitor("IDLE")
        try "tamper".write(toFile: try await slicedPath(version), atomically: false, encoding: .utf8)
        await control.requestSend(version)
        XCTAssertNil(control.sendRequest)
        XCTAssertEqual(app.feedback.error, "Dosya kayıttan sonra değişmiş; yeni sürüm olarak içe aktarın.")
    }

    func testStopNeedsConfirmation() async {
        app.monitor = Fixture.monitor("RUNNING")
        control.requestStop()
        XCTAssertTrue(control.confirmingStop)
        control.cancelStop()
        XCTAssertFalse(control.confirmingStop)
        await control.confirmStop()
        XCTAssertTrue(channel.commands.isEmpty)
        control.requestStop()
        await control.confirmStop()
        XCTAssertFalse(control.confirmingStop)
        XCTAssertEqual(channel.commands, [.stop])
    }

    func testPauseAndResumeFollowReportedState() async {
        app.monitor = Fixture.monitor("IDLE")
        XCTAssertFalse(control.canStop)
        control.requestStop()
        XCTAssertFalse(control.confirmingStop)
        await control.pause()
        await control.resume()
        XCTAssertTrue(channel.commands.isEmpty)
        app.monitor = Fixture.monitor("RUNNING")
        XCTAssertTrue(control.canPause)
        XCTAssertFalse(control.canResume)
        await control.pause()
        app.monitor = Fixture.monitor("PAUSE")
        XCTAssertTrue(control.canResume)
        XCTAssertTrue(control.canStop)
        await control.resume()
        XCTAssertEqual(channel.commands, [.pause, .resume])
        XCTAssertEqual(app.feedback.toast?.text, "Baskı devam ediyor")
    }

    func testFinishedPrintFileIsFetchedArchivedAndReviewed() async throws {
        try await startArchive()
        channel.downloadSource = Fixture.file("plates.gcode.3mf")
        var report = PrinterReport()
        report.gcode_state = "RUNNING"
        report.gcode_file = "Kapı kolu.gcode.3mf"
        report.subtask_name = "Kapı kolu"
        report.task_id = "1"
        await app.handle(.printState(report), session: app.printerSession, serial: serial)
        report.gcode_state = "FINISH"
        report.gcode_file = ""
        await app.handle(.printState(report), session: app.printerSession, serial: serial)

        XCTAssertEqual(channel.downloads.first?.first, "/Kapı kolu.gcode.3mf")
        let job = try XCTUnwrap(app.jobs.first)
        XCTAssertEqual(job.link_evidence, "printer_file")
        XCTAssertEqual(app.versions.first?.project, "kapi_kolu")
        XCTAssertEqual(app.versions.first?.id, job.version_id)
        // Bitiş kaydı hemen bekleyen kontrollere girer; dosyanın bağlanması aynı işi yeniden sormaz.
        guard case .pendingFilamentChecks(let pending, restore: false)? = coordinator.routes.first else { return XCTFail("\(coordinator.routes)") }
        XCTAssertEqual(pending.map(\.id), [job.id])
        let build = try XCTUnwrap(app.builds.first)
        XCTAssertEqual(job.build_id, build.id, "yazıcıdan alınan baskı işine bağlanır")
        XCTAssertEqual(coordinator.routes.dropFirst(), [.printFinished(job, build: build.id)], "tek tablalı işin beğenisi bitişte sorulur")
        XCTAssertEqual(test.workspace.notifications, ["job-" + job.id])
        XCTAssertNil(app.feedback.error)
    }

    func testPrintedFileIsFoundFromArchiveAfterRestartDuringPrint() async throws {
        try await startArchive()
        channel.downloadSource = Fixture.file("plates.gcode.3mf")
        var report = PrinterReport()
        report.gcode_state = "RUNNING"
        report.gcode_file = "Kapı kolu.gcode.3mf"
        report.task_id = "1"
        await app.handle(.printState(report), session: app.printerSession, serial: serial)
        for _ in 0..<50 where test.store.batches.isEmpty { try await Task.sleep(nanoseconds: 10_000_000) }

        let feedback = Feedback()
        let restarted = AppModel(feedback: feedback, workspace: test.workspace, defaults: test.defaults, catalog: test.catalog,
                                 data: RecordData(store: test.store, feedback: feedback))
        restarted.data.start()
        restarted.root = app.root
        await restarted.start()
        restarted.channel = channel
        restarted.coordinator = coordinator
        report.gcode_state = "FINISH"
        report.gcode_file = ""
        await restarted.handle(.printState(report), session: restarted.printerSession, serial: serial)

        XCTAssertEqual(channel.downloads.first?.first, "/Kapı kolu.gcode.3mf")
        XCTAssertEqual(try XCTUnwrap(restarted.jobs.first).link_evidence, "printer_file")
        XCTAssertNil(restarted.feedback.error)
    }

    func testUnfetchedFileIsRetriedOnNextConnectionAndLinksOpenReview() async throws {
        try await startArchive()
        var report = PrinterReport()
        report.gcode_state = "RUNNING"
        report.gcode_file = "Kapı kolu.gcode.3mf"
        report.task_id = "1"
        await app.handle(.printState(report), session: app.printerSession, serial: serial)
        report.gcode_state = "FINISH"
        await app.handle(.printState(report), session: app.printerSession, serial: serial)
        let review = ReviewViewModel(job: try XCTUnwrap(app.jobs.first), app: app)
        XCTAssertTrue(review.needsVersionChoice)
        await app.handle(.printState(report), session: app.printerSession, serial: serial)
        XCTAssertEqual(channel.downloads.count, 1)

        channel.downloadSource = Fixture.file("plates.gcode.3mf")
        app.disconnect()
        app.channel = channel
        await app.handle(.printState(report), session: app.printerSession, serial: serial)

        XCTAssertEqual(channel.downloads.count, 2)
        XCTAssertEqual(channel.downloads.last?.first, "/Kapı kolu.gcode.3mf")
        XCTAssertFalse(review.needsVersionChoice)
        XCTAssertEqual(review.job.version_id, app.versions.first?.id)
    }

    func testMissingPrintedFileLeavesJobForManualChoice() async throws {
        try await startArchive()
        var report = PrinterReport()
        report.gcode_state = "RUNNING"
        report.subtask_name = "kayip"
        report.task_id = "1"
        await app.handle(.printState(report), session: app.printerSession, serial: serial)
        report.gcode_state = "FINISH"
        await app.handle(.printState(report), session: app.printerSession, serial: serial)

        XCTAssertEqual(channel.downloads.count, 1)
        XCTAssertFalse(try XCTUnwrap(app.jobs.first).isLinked)
        XCTAssertTrue(app.versions.isEmpty)
        XCTAssertEqual(app.feedback.toast, Feedback.Toast(text: "Basılan dosya yazıcıda bulunamadı", isInfo: true))
    }
    /// PD-06: sürüm başka yoldan (Sürümler ekranı, ajan) silinince açık Yazdır sayfası kapanır.
    func testDeletedVersionClosesTheSendSheet() async throws {
        let version = try await archiveVersion()
        app.monitor = Fixture.monitor("IDLE")
        await control.requestSend(version)
        XCTAssertNotNil(control.sendRequest)
        try await app.data.write(deletingVersions: [version.id])
        XCTAssertNil(control.sendRequest)
        XCTAssertNil(control.plates)
        XCTAssertEqual(coordinator.dismissals, 1)
        XCTAssertEqual(app.feedback.error, PrintControlModel.deletedVersionText)
    }

    /// PD-06: yükleme sürerken silinen sürüme başlatma komutu gitmez, rezervasyon bırakılır.
    func testVersionDeletedDuringUploadIsNeverStarted() async throws {
        let version = try await archiveVersion()
        app.monitor = Fixture.monitor("IDLE")
        await control.requestSend(version)
        try await confirmReadiness()
        let app = self.app!, id = version.id
        channel.onUpload = { await Task { @MainActor in try? await app.data.write(deletingVersions: [id]) }.value }
        await control.confirmSend()
        XCTAssertEqual(channel.uploads.count, 1)
        XCTAssertTrue(channel.commands.isEmpty)
        XCTAssertNil(control.sendRequest)
        XCTAssertEqual(app.feedback.error, PrintControlModel.deletedVersionText)
        let serial = serial
        let pending = try await app.archive { try $0.setting("sent:" + serial) }
        XCTAssertTrue(pending.isEmpty)
        XCTAssertFalse(app.jobs.contains { $0.version_id == id && $0.state == PrintJob.sentState })
    }

    func testSessionChangeDuringUploadNeverSendsPrintCommand() async throws {
        let version = try await archiveVersion()
        app.monitor = Fixture.monitor("IDLE")
        await control.requestSend(version)
        try await confirmReadiness()
        let app = self.app!
        channel.onUpload = { await MainActor.run { app.disconnect() } }
        await control.confirmSend()
        XCTAssertEqual(channel.uploads.count, 1)
        XCTAssertTrue(channel.commands.isEmpty)
        XCTAssertNotNil(control.sendFailure)
    }
    func testUploadProgressNeverGoesBackAndClearsAfterSend() async throws {
        let version = try await archiveVersion()
        app.monitor = Fixture.monitor("IDLE")
        await control.requestSend(version)
        try await confirmReadiness()
        channel.uploadProgress = [100, 40, 300]
        let seen = SeenBytes()
        let control = self.control!
        channel.onUpload = { seen.value = await MainActor.run { control.transfer?.bytes } }
        await control.confirmSend()
        XCTAssertEqual(seen.value, 300)
        XCTAssertNil(control.transfer)
    }
    func testUnknownCommandOutcomeCannotBeRetriedAsAnotherPrint() async throws {
        let version = try await archiveVersion()
        app.monitor = Fixture.monitor("IDLE")
        await control.requestSend(version)
        try await confirmReadiness()
        channel.sendError = AppFailure(message: "Onay alınamadı")
        await control.confirmSend()
        XCTAssertEqual(channel.uploads.count, 1)
        channel.sendError = nil
        await control.confirmSend()
        XCTAssertEqual(channel.uploads.count, 1)
        XCTAssertTrue(channel.commands.isEmpty)
        let serial = serial
        let pending = try await app.archive { try $0.setting("sent:" + serial) }
        XCTAssertFalse(pending.isEmpty)
    }
    func testPreparedVersionOffersExactlyTheSpoolsUsedOnSelectedPlate() async throws {
        try await startArchive()
        let pla = try test.addFilament(brand: "Porima", material: "PLA", color: "Siyah", hex: "000000")
        let petg = try test.addFilament(brand: "Porima", material: "PETG", color: "Mavi", hex: "0000FF")
        let version = try await app.archive { store in
            let version = try store.importVersion(project: "test", variant: "a1", modelPath: Fixture.file("preparation.3mf"), slicedPath: Fixture.file("prepared.gcode.3mf"))
            return try store.saveRecipe(version, recipe: .init(source: "https://makerworld.com/en/models/746690", profileID: "679824", assignments: [
                .init(slot: 1, filamentID: pla.id, profileName: "Porima PLA"), .init(slot: 2, filamentID: petg.id, profileName: "Porima PETG")]))
        }
        test.store.put([version])
        app.monitor = Fixture.monitor("IDLE")
        await control.requestSend(version)
        XCTAssertEqual(control.offeredFilaments.map(\.id), [pla.id])
        XCTAssertEqual(control.selectedFilamentIDs, [pla.id])
        XCTAssertFalse(control.filamentReady)
        control.plate = 2
        XCTAssertEqual(control.offeredFilaments.map(\.id), [petg.id])
        XCTAssertEqual(control.selectedFilamentIDs, [petg.id])
        control.bedReady = true; control.selectedFilamentIDs = [pla.id,petg.id]; control.filamentReady = true
        XCTAssertFalse(control.readinessConfirmed)
        await control.confirmSend()
        XCTAssertTrue(channel.uploads.isEmpty)
        XCTAssertTrue(channel.commands.isEmpty)
    }

    /// docs/memory-bank/filament-settings.md (FS-07): reçeteli sürümde de plakanın sıcaklıkları gönderimde makaranın aralığına karşı
    /// yeniden denetlenir; sayfa sıcaklıkları gösterir.
    func testPreparedVersionRechecksTemperaturesAgainstTheRecipeSpoolAtSend() async throws {
        try await startArchive()
        let narrow = FilamentLimits(nozzleMin: 150, nozzleMax: 160, bedMin: 0, bedMax: 120)
        let pla = try test.addFilament(brand: "Porima", material: "PLA", color: "Siyah", hex: "000000", limits: narrow)
        let petg = try test.addFilament(brand: "Porima", material: "PETG", color: "Mavi", hex: "0000FF")
        let sliced = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".gcode.3mf").path
        defer { try? FileManager.default.removeItem(atPath: sliced) }
        try FileManager.default.copyItem(atPath: Fixture.file("imported-profiles.gcode.3mf"), toPath: sliced)
        try ProjectSettings.add(["filament_settings_id": ["Porima PLA @BBL A1", "Porima PETG @BBL A1"], "filament_type": ["PLA", "PETG"],
                                 "nozzle_temperature": ["230", "250"], "nozzle_temperature_initial_layer": ["230", "250"], "hot_plate_temp": ["55", "70"]], to: sliced)
        let version = try await app.archive { store in
            let version = try store.importVersion(project: "test", variant: "a1", modelPath: Fixture.file("preparation.3mf"), slicedPath: sliced)
            return try store.saveRecipe(version, recipe: .init(source: "https://makerworld.com/en/models/746690", profileID: "679824", assignments: [
                .init(slot: 1, filamentID: pla.id, profileName: "Porima PLA @BBL A1"), .init(slot: 2, filamentID: petg.id, profileName: "Porima PETG @BBL A1")]))
        }
        test.store.put([version])
        app.monitor = Fixture.monitor("IDLE")
        await control.requestSend(version)
        let blocker = try XCTUnwrap(control.filamentBlocker)
        XCTAssertTrue(blocker.contains("üretici aralığı 150–160 °C"), blocker)
        XCTAssertNotNil(control.temperatureSummary)
        control.bedReady = true; control.filamentReady = true
        XCTAssertFalse(control.readinessConfirmed)
        await control.confirmSend()
        XCTAssertEqual(control.sendFailure, blocker)
        XCTAssertTrue(channel.uploads.isEmpty)
    }

    /// docs/memory-bank/filament-settings.md (FS-05): reçetesiz sürümde yalnız yuva ayarına uyan makara sunulur; uyan yoksa gönderilmez.
    func testImportedVersionOffersOnlyMatchingSpoolsAndBlocksAPlateNoSpoolFits() async throws {
        try await startArchive()
        let pla = try test.addFilament(brand: "Porima", material: "PLA", color: "Siyah", hex: "000000")
        _ = try test.addFilament(brand: "Bambu", material: "PLA Basic", color: "Beyaz", hex: "FFFFFF")
        let version = try await app.archive {
            try $0.importVersion(project: "test", variant: "a1", modelPath: Fixture.file("preparation.3mf"), slicedPath: Fixture.file("imported-profiles.gcode.3mf"))
        }
        test.store.put([version])
        app.monitor = Fixture.monitor("IDLE")
        await control.requestSend(version)
        XCTAssertEqual(control.offeredFilaments.map(\.id), [pla.id])
        XCTAssertNil(control.filamentBlocker)
        XCTAssertTrue(control.selectedFilamentIDs.isEmpty)
        control.plate = 2
        XCTAssertEqual(control.offeredFilaments, [])
        XCTAssertEqual(control.filamentBlocker, "Plaka 2, yuva 2: Porima PETG @BBL A1 ayarına uyan kullanılabilir makara yok.")
        control.bedReady = true; control.filamentReady = true
        XCTAssertFalse(control.readinessConfirmed)
        await control.confirmSend()
        XCTAssertEqual(control.sendFailure, control.filamentBlocker)
        XCTAssertTrue(channel.uploads.isEmpty)
    }

    /// docs/memory-bank/filament-settings.md (FS-06): yazıcıya girilmiş makara dosyanın profilinden farklıysa teyit istenir.
    func testPrinterSpoolThatDiffersFromTheFileNeedsAcknowledgement() async throws {
        let version = try await archiveVersion()
        var monitor = Fixture.monitor("IDLE")
        var tray = PrinterSpool(); tray.tray_type = "PETG"; tray.tray_info_idx = "GFG99"
        monitor.data.vt_tray = tray
        app.monitor = monitor
        await control.requestSend(version)
        try await confirmReadiness()
        XCTAssertEqual(control.trayMismatch, "Yazıcıda tanımlı makara PETG · GFG99; dosya Porima PLA @BBL A1 ile dilimlendi.")
        XCTAssertFalse(control.readinessConfirmed)
        control.trayAcknowledged = true
        XCTAssertTrue(control.readinessConfirmed)
        control.plate = 1
        XCTAssertFalse(control.trayAcknowledged)
        tray.tray_type = "PLA"; tray.tray_info_idx = "GFL99"
        monitor.data.vt_tray = tray
        app.monitor = monitor
        XCTAssertNil(control.trayMismatch)
    }

}

private final class SeenBytes: @unchecked Sendable {
    var value: UInt64?
}
