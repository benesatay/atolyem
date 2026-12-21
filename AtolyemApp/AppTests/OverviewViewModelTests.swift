import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class OverviewViewModelTests: XCTestCase {
    func testMetricsAndPendingReviewsFollowArchive() {
        let test = TestApp(), app = test.model, coordinator = FakeCoordinator()
        let overview = OverviewViewModel(app: app, control: PrintControlModel(app: app), coordinator: coordinator)
        let waiting = Fixture.job(state: "FINISH")
        test.put(models: (1...5).map { Fixture.model(id: "\($0)") })
        test.store.put([Fixture.version(id: "v1", final: 1), Fixture.version(id: "v2", final: 0)])
        let plates = [BuildPlate(number: 1, name: "01", parts: "p1"), BuildPlate(number: 2, name: "02", parts: "p2")]
        test.store.put([PrintBuild(id: "b1", project: "p", created: "1", plates: plates), PrintBuild(id: "b2", project: "p", created: "2", plates: [plates[0]])])
        let attempt = { (build: String) in
            PrintJob(id: "a-" + build, state: "FINISH", started: "s", link_evidence: "printer_file", build_id: build, build_plate: 1, plate_parts: "p1")
        }
        test.put(jobs: [waiting, Fixture.job(state: "FAILED", verdict: "failed"), Fixture.job(state: "prepared"), attempt("b1"), attempt("b2")])
        XCTAssertEqual(overview.pendingReviews.map(\.id), [waiting.id], "işe bağlı baskı tek başına sorulmaz")
        XCTAssertEqual(overview.reviewBuilds.map(\.id), ["b2"])
        XCTAssertEqual(overview.ongoingBuilds.map(\.id), ["b1"])
        XCTAssertEqual(overview.ongoingBuilds.first?.subtitle, "1/2 tabla tamamlandı · 1 deneme")
        XCTAssertEqual(overview.metrics.map(\.title), ["Devam eden iş", "Tamamlanan iş", "Baskı denemesi", "Nihai sürüm"])
        XCTAssertEqual(overview.metrics.map(\.value), [1, 1, 4, 1])

        overview.metrics[3].open()
        overview.pendingReviews[0].review()
        overview.reviewBuilds[0].open()
        overview.printer.connect()
        XCTAssertEqual(coordinator.routes, [.tab(.versions), .sheet(.review(waiting)), .sheet(.build("b2")), .tab(.connection)])
    }

    func testShowsAtMostThreePendingReviews() {
        let test = TestApp(), app = test.model
        let overview = OverviewViewModel(app: app, control: PrintControlModel(app: app))
        test.put(jobs: (0..<5).map { _ in Fixture.job(state: "FINISH") })
        XCTAssertEqual(overview.pendingReviews.count, 3)
    }
}
