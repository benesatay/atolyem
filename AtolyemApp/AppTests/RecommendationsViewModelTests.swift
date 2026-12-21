import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class RecommendationsViewModelTests: XCTestCase {
    func testButtonAsksForCandidatesUntilLoaded() {
        XCTAssertEqual(RecommendationsViewModel(app: TestApp().model).loadTitle, "Aday getir")
    }

    func testLoadBeforeRecordsAreReadKeepsListAndSaysWhy() async {
        let test = TestApp(loaded: false)
        let recommendations = RecommendationsViewModel(app: test.model)
        await recommendations.load()
        XCTAssertTrue(recommendations.rows.isEmpty)
        XCTAssertEqual(test.model.feedback.error, RecordData.loadingMessage)
    }

    func testEmptyResultIsSaid() async {
        let test = TestApp()
        test.put(models: [Fixture.model(id: "1")])
        test.store.put([CatalogFeedback(id: "f", model_id: "1", event_time: "t", event_type: "rejected")])
        let recommendations = RecommendationsViewModel(app: test.model)
        await recommendations.load()
        XCTAssertTrue(recommendations.rows.isEmpty)
        XCTAssertNil(test.model.feedback.error)
        XCTAssertEqual(test.model.feedback.toast, Feedback.Toast(text: "Koleksiyonda şu an önerilecek aday yok", isInfo: true))
        XCTAssertTrue(test.store.batches.isEmpty, "aday yoksa gün kaydedilmez")
    }

    /// Günün seçimi bir kez kayıtlara yazılır; yeniden yükleme aynı adayları getirir, geri bildirim çoğalmaz.
    func testDailyPicksAreWrittenOnceWithMainCandidateFirst() async {
        let test = TestApp()
        test.put(models: [Fixture.model(id: "1", minutes: 300), Fixture.model(id: "2", collections: ["ev/organizasyon"], minutes: 60)])
        let recommendations = RecommendationsViewModel(app: test.model)
        await recommendations.load()
        XCTAssertEqual(recommendations.rows.map(\.model.id), ["2", "1"])
        XCTAssertEqual(recommendations.rows.map(\.badge), ["Ana aday", nil])
        await recommendations.load()
        XCTAssertEqual(recommendations.rows.map(\.model.id), ["2", "1"])
        XCTAssertEqual(test.store.documents[CatalogRecommendation.collection]?.count, 1)
        XCTAssertEqual(test.model.data.modelFeedback.map(\.model_id).sorted(), ["1", "2"])
        XCTAssertNil(test.model.feedback.error)
    }
}
