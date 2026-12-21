import XCTest
@testable import Atolyem
@testable import AtolyemKit

@MainActor
final class ModelDetailViewModelTests: XCTestCase {
    private var test: TestApp!
    private var coordinator: FakeCoordinator!
    private var detail: ModelDetailViewModel!
    private let model = Fixture.model(id: "42")

    override func setUp() async throws {
        test = TestApp()
        coordinator = FakeCoordinator()
        detail = ModelDetailViewModel(item: model, app: test.model, coordinator: coordinator)
    }

    func testCopyLinkUsesPasteboardAndConfirms() {
        detail.copyLink()
        XCTAssertEqual(test.workspace.copied, [model.url])
        XCTAssertEqual(test.model.feedback.toast?.text, "Bağlantı kopyalandı")
    }

    func testOpenInBrowserReportsFailure() {
        detail.openInBrowser()
        XCTAssertEqual(coordinator.opened, [model.makerWorldURL!])
        XCTAssertNil(test.model.feedback.error)
        coordinator.opens = false
        detail.openInBrowser()
        XCTAssertEqual(test.model.feedback.error, "Model bağlantısı varsayılan tarayıcıda açılamadı.")
    }

    func testSignInOpensGivenPageOrModelPage() {
        let page = URL(string: "https://makerworld.com/en/sign-in")!
        detail.signInNeeded(page: page)
        detail.signInNeeded(page: nil)
        XCTAssertEqual(coordinator.opened, [page, model.makerWorldURL!])
        XCTAssertEqual(test.model.feedback.toast, Feedback.Toast(text: "Giriş için MakerWorld tarayıcıda açıldı", isInfo: true))
    }

    func testSignInPageThatDoesNotOpenIsReported() {
        coordinator.opens = false
        detail.signInNeeded(page: nil)
        XCTAssertEqual(test.model.feedback.error, "MakerWorld giriş sayfası varsayılan tarayıcıda açılamadı.")
        XCTAssertNil(test.model.feedback.toast)
    }

    func testStudioLinkThatDoesNotOpenIsReportedAndNotRecorded() async {
        let link = URL(string: "bambustudioopen://deneme")!
        coordinator.opens = false
        await detail.openInStudio(link)
        XCTAssertEqual(coordinator.opened, [link])
        XCTAssertEqual(test.model.feedback.error, "Bambu Studio bağlantıyı açamadı. Studio'nun /Applications altında kurulu olduğunu kontrol et.")
        XCTAssertNil(test.model.feedback.toast)
    }

    func testStudioLinkAndRejectionAreConfirmedAndWrittenToTheRecords() async throws {
        test.put(models: [model])
        await detail.openInStudio(URL(string: "bambustudioopen://deneme")!)
        XCTAssertEqual(test.model.feedback.toast?.text, "Bambu Studio’da açılıyor")
        let rejected = await detail.reject()
        XCTAssertTrue(rejected, test.model.feedback.error ?? "")
        XCTAssertEqual(test.model.feedback.toast?.text, "Model bir daha önerilmeyecek")
        XCTAssertEqual(test.model.data.modelFeedback.map(\.model_id), ["42", "42"])
        XCTAssertEqual(Set(test.model.data.modelFeedback.map(\.event_type)), ["selected", "rejected"])
    }

    func testRejectingModelMissingFromCatalogIsReported() async {
        let rejected = await detail.reject()
        XCTAssertFalse(rejected)
        XCTAssertEqual(test.model.feedback.error, "Model bulunamadı.")
        XCTAssertTrue(test.store.batches.isEmpty)
    }

    func testLoadStartsStudioInBackgroundAndShowsStoredDetail() {
        let item = CatalogModel(id: "9", name: "Kutu", url: "https://makerworld.com/en/models/9", profiles: ["0.2 mm · 45 dk"], description: "Kısa")
        let detail = ModelDetailViewModel(item: item, app: test.model, coordinator: coordinator)
        detail.load()
        XCTAssertEqual(test.workspace.studioLaunches, 1)
        XCTAssertEqual(detail.profiles, ["0.2 mm · 45 dk"])
        XCTAssertEqual(detail.description, "Kısa")
    }
}
