import XCTest
@testable import Atolyem

@MainActor
final class MetricCardViewModelTests: XCTestCase {
    func testOpensItsTab() {
        let metric = MetricCardViewModel(title: "Baskı", value: 3, icon: "clock", tab: .jobs)
        var routes: [AppRoute] = []
        metric.onNavigate = { routes.append($0) }
        metric.open()
        XCTAssertEqual(routes, [.tab(.jobs)])
        XCTAssertEqual(metric.hint, "Baskılar ekranını açar")
    }
}
