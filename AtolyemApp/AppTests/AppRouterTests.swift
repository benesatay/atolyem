import XCTest
import AtolyemKit
@testable import Atolyem

@MainActor
final class AppRouterTests: XCTestCase {
    func testFinishedPrintAsksReviewThenFilamentEvenWhenReviewIsDeferred() {
        let router = AppRouter(), job = Fixture.job(state: "FINISH", checkPending: true)
        router.show(.printFinished(job, build: nil))
        XCTAssertEqual(router.sheet, .review(job))
        router.dismiss()
        XCTAssertNil(router.sheet)
        router.presentNextSheet()
        XCTAssertEqual(router.sheet, .filamentCheck(job))
        router.dismiss(); router.presentNextSheet()
        XCTAssertNil(router.sheet)
    }

    /// Gram düşümüyle kapanan kontrol sorulmaz; yalnız değerlendirme açılır (FB-04).
    func testFinishedPrintWithClosedFilamentCheckAsksOnlyReview() {
        let router = AppRouter(), job = Fixture.job(state: "FINISH")
        router.show(.printFinished(job, build: nil))
        XCTAssertEqual(router.sheet, .review(job))
        router.dismiss(); router.presentNextSheet()
        XCTAssertNil(router.sheet)
    }

    func testFinishedPrintWaitsForExistingSheetInsteadOfInterruptingIt() {
        let router = AppRouter(), job = Fixture.job(state: "FINISH")
        router.show(.sheet(.importVersion))
        router.show(.printFinished(job, build: nil))
        XCTAssertEqual(router.sheet, .importVersion)
        router.dismiss(); router.presentNextSheet()
        XCTAssertEqual(router.sheet, .review(job))
    }

    /// İşe bağlı baskı tek başına sorulmaz; son tablada işin beğenisi, ara tablada yalnız filament kontrolü açılır (PB-05).
    func testBuildPrintAsksBuildReviewOnlyOnTheLastPlate() {
        let router = AppRouter()
        let job = PrintJob(id: "j", state: "FINISH", started: "", link_evidence: "printer_file", filamentCheckPending: true, build_id: "b", build_plate: 2)
        router.show(.printFinished(job, build: nil))
        XCTAssertEqual(router.sheet, .filamentCheck(job))
        router.dismiss(); router.presentNextSheet()
        let last = PrintJob(id: "k", state: "FINISH", started: "", link_evidence: "printer_file", filamentCheckPending: true, build_id: "b", build_plate: 3)
        router.show(.printFinished(last, build: "b"))
        XCTAssertEqual(router.sheet, .build("b"))
        router.dismiss(); router.presentNextSheet()
        XCTAssertEqual(router.sheet, .filamentCheck(last))
    }

    func testManuallyReopenedReviewStillAsksPendingFilamentAfterLater() {
        let router = AppRouter(), job = Fixture.job(state: "FINISH")
        router.show(.pendingFilamentChecks([job], restore: false))
        router.show(.sheet(.review(job)))
        router.dismiss(); router.presentNextSheet()
        XCTAssertEqual(router.sheet, .filamentCheck(job))
    }

    func testRestartRestoresUnansweredFilamentQuestionWithoutReview() {
        let router = AppRouter(), job = Fixture.job(state: "FINISH")
        router.show(.pendingFilamentChecks([job], restore: true))
        XCTAssertEqual(router.sheet, .filamentCheck(job))
    }

    func testCompletedFilamentCheckIsNotAskedAfterManualReview() {
        let router = AppRouter(), job = Fixture.job(state: "FINISH")
        router.show(.pendingFilamentChecks([], restore: false))
        router.show(.sheet(.review(job)))
        router.dismiss(); router.presentNextSheet()
        XCTAssertNil(router.sheet)
    }

    func testShowsTabsAndSheetsAndDismisses() {
        let router = AppRouter()
        XCTAssertEqual(router.tab, .overview)
        XCTAssertFalse(router.isPresenting)
        router.show(.tab(.versions))
        router.show(.sheet(.importVersion))
        XCTAssertEqual(router.tab, .versions)
        XCTAssertEqual(router.sheet, .importVersion)
        XCTAssertTrue(router.isPresenting)
        router.dismiss()
        XCTAssertNil(router.sheet)
        XCTAssertEqual(router.tab, .versions)
    }

    func testCloseAllDropsQueuedSheetsSoNothingReopens() {
        let router = AppRouter(), job = Fixture.job(state: "FINISH", checkPending: true)
        router.show(.printFinished(job, build: nil))
        router.closeAll()
        router.presentNextSheet()
        XCTAssertNil(router.sheet)
    }
}
