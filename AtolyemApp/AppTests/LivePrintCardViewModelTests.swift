import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class LivePrintCardViewModelTests: XCTestCase {
    private func job(_ id: String, state: String, started: String, version: String? = "v1", plate: Int? = 3,
                     spools: [String] = ["f1"]) -> PrintJob {
        PrintJob(id: id, version_id: version, project: "Zürafa lamba", variant: "Gövde", number: 6, state: state, started: started,
                 link_evidence: "sent_from_app", filaments: plate.map { plate in spools.map { JobFilament(filament_id: $0, plate: plate) } } ?? [])
    }

    private func report(_ state: String, layer: Double? = nil, percent: Double? = nil) -> PrinterReport {
        var report = PrinterReport()
        report.gcode_state = state
        report.layer_num = layer
        report.mc_percent = percent
        return report
    }

    private func spool(_ id: String, label: String, hex: String = "") -> Filament {
        Filament(id: id, brand: "Porima", material: "PLA", color: "", hex: hex, profile: "", created: "", status: .pending, label: label)
    }

    private func summary(_ number: Int, name: String = "", seconds: Int? = 9_000, grams: Double? = 120,
                         slots: [PlatePreview.Filament] = [.init(slot: 1, type: "PLA", color: "#F2E6C8", grams: 120)]) -> PlatePreview {
        PlatePreview(number: number, name: name, seconds: seconds, grams: grams, filaments: slots, image: nil)
    }

    private func makeModel(plates: [PlatePreview] = [1, 2, 3].map { PlatePreview(number: $0, name: "", seconds: nil, grams: nil, filaments: [], image: nil) },
                           loaded: @escaping (String, Int) -> Void = { _, _ in }) -> LivePrintCardViewModel {
        LivePrintCardViewModel(makePreview: { version in
            ToolpathPreviewViewModel(versionID: version) { plate, _ in
                await MainActor.run { loaded(version, plate) }
                return ToolpathSamples.toolpath(layers: 5)
            }
        }, platePreviews: { _ in plates })
    }

    private func waitForDetails(_ model: LivePrintCardViewModel) async throws {
        for _ in 0..<100 where model.details?.grams == nil { try await Task.sleep(nanoseconds: 5_000_000) }
    }

    func testCurrentPrintIsTheLatestLinkedRunningJobAndItsSpoolPlate() {
        let jobs = [
            job("old", state: "FINISH", started: "2026-11-21T10:00:00+03:00", version: "v0"),
            job("studio", state: "RUNNING", started: "2026-11-22T15:00:00+03:00", version: nil),
            job("live", state: "RUNNING", started: "2026-11-22T14:41:13+03:00", version: "v1", plate: 3),
        ]
        XCTAssertEqual(LivePrintCardViewModel.current(jobs: jobs, report: report("RUNNING")), .init(versionID: "v1", plate: 3),
                       "sürüme bağlanmamış iş atlanır")
        XCTAssertEqual(LivePrintCardViewModel.current(jobs: jobs, report: report("PAUSE"))?.versionID, "v1")
        for idle in ["IDLE", "FINISH", "PREPARE", ""] {
            XCTAssertNil(LivePrintCardViewModel.current(jobs: jobs, report: report(idle)), "\(idle): baskı yoksa bölüm yok")
        }
        XCTAssertNil(LivePrintCardViewModel.current(jobs: [jobs[0]], report: report("RUNNING")), "biten iş süren baskı değildir")
    }

    func testShowsThePrintedPlateUpToTheReportedLayerAndFollowsIt() async {
        var loads: [String] = []
        let model = makeModel { loads.append("\($0)#\($1)") }
        let jobs = [job("live", state: "RUNNING", started: "2026-11-22T14:41:13+03:00")]
        model.update(.init(jobs: jobs, report: report("RUNNING", layer: 2)))
        let preview = try? XCTUnwrap(model.preview)
        XCTAssertEqual(model.plate, 3)
        XCTAssertEqual(model.title, "Basılan plaka · Plaka 3")
        if let preview { await ToolpathSamples.settle(preview) }
        XCTAssertEqual(loads, ["v1#3"])
        XCTAssertEqual(preview?.layerCount, 5)
        XCTAssertEqual(preview?.topLayer, 1, "yazıcının 2. katmanı: ikinci katmana kadar çizilir")

        model.update(.init(jobs: jobs, report: report("RUNNING", layer: 4)))
        XCTAssertEqual(preview?.topLayer, 3, "katman ilerleyince görünüm güncellenir")
        model.update(.init(jobs: jobs, report: report("PAUSE", layer: 9)))
        XCTAssertEqual(preview?.topLayer, 4, "yolun katman sayısını aşmaz")
        XCTAssertTrue(model.preview === preview, "aynı baskıda G-code yeniden okunmaz")
        XCTAssertEqual(loads.count, 1)

        model.update(.init(jobs: jobs, report: report("FINISH")))
        XCTAssertNil(model.preview, "baskı bitince bölüm kaybolur")
        XCTAssertNil(model.plate)
    }

    func testManualLayerStaysSelectedUntilReturningToLatestReport() async throws {
        let model = makeModel()
        let jobs = [job("live", state: "RUNNING", started: "1")]
        model.update(.init(jobs: jobs, report: report("RUNNING", layer: 2)))
        let preview = try XCTUnwrap(model.preview)
        await ToolpathSamples.settle(preview)
        preview.setTopLayer(1)
        preview.setOnlyTopLayer(true)
        XCTAssertFalse(preview.canReturnToLive)

        preview.setTopLayer(0)
        XCTAssertTrue(preview.canReturnToLive)
        model.update(.init(jobs: jobs, report: report("RUNNING", layer: 4)))
        XCTAssertEqual(preview.topLayer, 0)
        XCTAssertTrue(preview.canReturnToLive)

        preview.returnToLive()
        XCTAssertEqual(preview.topLayer, 3)
        XCTAssertFalse(preview.canReturnToLive)
        XCTAssertTrue(preview.onlyTopLayer)
        model.update(.init(jobs: jobs, report: report("RUNNING", layer: 5)))
        XCTAssertEqual(preview.topLayer, 4)
        preview.setTopLayer(2)
        preview.setTopLayer(4)
        XCTAssertFalse(preview.canReturnToLive)
    }

    func testUnknownPlateIsFoundOnlyWhenTheVersionHasOnePlate() async throws {
        let jobs = [job("live", state: "RUNNING", started: "2026-11-22T14:41:13+03:00", plate: nil)]
        let single = makeModel(plates: [summary(1)])
        single.update(.init(jobs: jobs, report: report("RUNNING", layer: 1)))
        for _ in 0..<100 where single.preview == nil { try await Task.sleep(nanoseconds: 5_000_000) }
        XCTAssertEqual(single.plate, 1)

        let several = makeModel(plates: [summary(1), summary(2)])
        several.update(.init(jobs: jobs, report: report("RUNNING", layer: 1)))
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertNil(several.preview, "çok plakalı sürümde hangi plakanın basıldığı bilinmeden gösterilmez")
    }

    func testDetailsShowTheVersionPlateSpoolGramsAndEstimate() async throws {
        let model = makeModel(plates: [summary(3, name: "Gövde"), summary(1)])
        let jobs = [job("live", state: "RUNNING", started: "2026-11-22T14:41:13+03:00")]
        model.update(.init(jobs: jobs, report: report("RUNNING", layer: 2, percent: 40), inventory: [spool("f1", label: "Krem 3")]))
        try await waitForDetails(model)
        XCTAssertEqual(model.title, "Basılan plaka · Plaka 3 · Gövde")
        let details = try XCTUnwrap(model.details)
        XCTAssertEqual(details.version, "Zürafa lamba · Gövde · V6")
        XCTAssertEqual(details.filaments, [.init(label: "Yuva 1 · PLA · Krem 3 · 120 g", hex: "F2E6C8")], "tek yuva tek makarayla eşlenir")
        XCTAssertEqual(details.grams, "Toplam 120 g · ~48 g harcandı · ~72 g kaldı", "harcanan, yazıcının yüzdesiyle orantılanır")
        XCTAssertEqual(details.duration, "Tahmini süre " + JobState.remaining(150))

        model.update(.init(jobs: jobs, report: report("RUNNING", layer: 3, percent: 75), inventory: [spool("f1", label: "Krem 3")]))
        XCTAssertEqual(model.details?.grams, "Toplam 120 g · ~90 g harcandı · ~30 g kaldı", "ilerleme değişince güncellenir")
        model.update(.init(jobs: jobs, report: report("FINISH")))
        XCTAssertNil(model.details)
    }

    func testSpoolsAreMatchedToSlotsOnlyByRecipeOrOneToOne() {
        let slots: [PlatePreview.Filament] = [.init(slot: 1, type: "PLA", color: "", grams: 30), .init(slot: 2, type: "PLA", color: "", grams: 10)]
        let printed = job("live", state: "RUNNING", started: "1", spools: ["a", "b"])
        let inventory = [spool("a", label: "Beyaz", hex: "FFFFFF"), spool("b", label: "Siyah", hex: "000000")]
        let recipe = PreparationRecipe(source: "s", profileID: "p", assignments: [MaterialAssignment(slot: 1, filamentID: "b", profileName: ""),
                                                                                  MaterialAssignment(slot: 2, filamentID: "a", profileName: "")])
        let matched = LivePrintCardViewModel.details(job: printed, plate: summary(3, slots: slots), report: report("RUNNING"), inventory: inventory, recipe: recipe)
        XCTAssertEqual(matched.filaments, [.init(label: "Yuva 1 · PLA · Siyah · 30 g", hex: "000000"), .init(label: "Yuva 2 · PLA · Beyaz · 10 g", hex: "FFFFFF")],
                       "dosyada renk yoksa makaranın rengi")
        XCTAssertEqual(matched.grams, "Toplam 120 g", "yüzde bilinmiyorsa yalnız toplam")

        let unmatched = LivePrintCardViewModel.details(job: printed, plate: summary(3, slots: slots), report: report("RUNNING"), inventory: inventory, recipe: nil)
        XCTAssertEqual(unmatched.filaments.map(\.label), ["Yuva 1 · PLA · 30 g", "Yuva 2 · PLA · 10 g"], "reçetesiz çok yuvada makara tahmin edilmez")

        let unread = LivePrintCardViewModel.details(job: printed, plate: nil, report: report("RUNNING", percent: 50), inventory: inventory, recipe: nil)
        XCTAssertEqual(unread.filaments.map(\.label), ["PLA · Beyaz", "PLA · Siyah"], "plaka özeti okunamazsa işin makaraları")
        XCTAssertNil(unread.grams)
        XCTAssertNil(unread.duration)
    }
}
