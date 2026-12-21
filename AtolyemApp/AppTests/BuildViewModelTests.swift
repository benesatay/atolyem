import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class BuildViewModelTests: XCTestCase {
    /// Tablası kanıtlanamayan baskı bir kez eşlenir; iş ancak bütün tablaları basılınca bir kez değerlendirilir (PB-03, PB-05).
    func testUnmatchedPrintIsAssignedOnceAndCompleteBuildIsReviewedOnce() async throws {
        let test = TestApp(), app = test.model
        let plates = [BuildPlate(number: 1, name: "01_govde", parts: "p1"), BuildPlate(number: 2, name: "", parts: "p2")]
        test.store.put([PrintBuild(id: "b", project: "p", created: "1", plates: plates, planned: true)])
        test.put(jobs: [
            PrintJob(id: "a", state: "FINISH", started: "1", ended: "1", link_evidence: "printer_file", build_id: "b", build_plate: 1, plate_parts: "p1"),
            PrintJob(id: "c", state: "FINISH", started: "2", ended: "2", link_evidence: "printer_file", build_id: "b"),
        ])
        let model = BuildViewModel(buildID: "b", app: app, control: PrintControlModel(app: app))
        XCTAssertEqual(model.unmatched.map(\.id), ["c"])
        XCTAssertEqual(model.plates.map(\.plate.title), ["01_govde", "Tabla 2"])
        XCTAssertEqual(model.plates.map(\.status.title), ["Tamamlandı", "Bekliyor"])
        XCTAssertFalse(model.asksReview)
        let early = await model.review(liked: true)
        XCTAssertFalse(early, "bitmemiş iş değerlendirilmez")

        await model.assign(try XCTUnwrap(model.unmatched.first), plate: 2)
        XCTAssertTrue(model.unmatched.isEmpty)
        XCTAssertEqual(model.summary, "2/2 tabla tamamlandı · 2 deneme")
        XCTAssertTrue(model.asksReview)
        let saved = await model.review(liked: true)
        XCTAssertTrue(saved)
        XCTAssertEqual(app.builds.first?.verdict, PrintBuild.liked)
        XCTAssertFalse(model.asksReview)
        XCTAssertEqual(model.verdict, "Beğendin")
    }
}
