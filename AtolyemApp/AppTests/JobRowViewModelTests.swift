import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class JobRowViewModelTests: XCTestCase {
    func testWaitingJobAsksForReview() {
        let job = Fixture.job(state: "FINISH")
        let row = JobRowViewModel(job: job, title: "Kapı Kolu")
        XCTAssertEqual(row.title, "Kapı Kolu")
        XCTAssertTrue(row.awaitsReview)
        XCTAssertNil(row.note)
        var routes: [AppRoute] = []
        row.onNavigate = { routes.append($0) }
        row.review()
        XCTAssertEqual(routes, [.sheet(.review(job))])
    }

    func testReviewedJobShowsVerdictAndLinkedVersion() {
        let job = PrintJob(id: "1", version_id: "v", variant: "standart", number: 2, state: "FINISH", started: "2026-10-17T10:00:00Z", verdict: "final", note: "Güzel", link_evidence: "printer_file")
        let row = JobRowViewModel(job: job, title: "Baskı")
        XCTAssertFalse(row.awaitsReview)
        XCTAssertEqual(row.subtitle, "17 Eki 2026 · standart · V2")
        XCTAssertEqual(row.note, "Güzel")
        XCTAssertEqual(row.badge, StateLabel.verdict(.final))
        XCTAssertEqual(JobRowViewModel(job: Fixture.job(state: "RUNNING"), title: "").badge, StateLabel.job("RUNNING"))
    }
}
