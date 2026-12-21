import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class JobsViewModelTests: XCTestCase {
    func testPreparedRecordsAreNotListedAsPrints() {
        let test = TestApp(), app = test.model
        let jobs = JobsViewModel(app: app)
        let printed = Fixture.job(state: "FINISH")
        test.put(jobs: [printed, Fixture.job(state: "prepared")])
        XCTAssertEqual(jobs.rows.map(\.id), [printed.id])
    }

    func testReviewButtonOpensReviewSheet() throws {
        let test = TestApp(), app = test.model, coordinator = FakeCoordinator()
        let jobs = JobsViewModel(app: app, coordinator: coordinator)
        let waiting = Fixture.job(state: "FINISH")
        test.put(jobs: [waiting])
        try XCTUnwrap(jobs.rows.first).review()
        XCTAssertEqual(coordinator.routes, [.sheet(.review(waiting))])
    }

    func testFilamentCheckButtonOpensTheCheckNotTheReview() {
        let test = TestApp(), coordinator = FakeCoordinator()
        let jobs = JobsViewModel(app: test.model, coordinator: coordinator)
        let job = Fixture.job(state: "FINISH")
        jobs.checkFilaments(job)
        XCTAssertEqual(coordinator.routes, [.sheet(.filamentCheck(job))])
    }
}
