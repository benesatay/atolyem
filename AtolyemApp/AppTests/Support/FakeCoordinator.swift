import Foundation
@testable import Atolyem

/// Gezinme isteklerini kaydeder; `open` sonucu `opens` ile belirlenir.
@MainActor final class FakeCoordinator: Coordinator {
    private(set) var routes: [AppRoute] = []
    private(set) var dismissals = 0
    private(set) var opened: [URL] = []
    private var sheet: AppSheet?
    var isPresenting = false
    var opens = true

    func isPresenting(_ route: AppRoute) -> Bool {
        guard case .sheet(let expected) = route else { return false }
        return sheet == expected
    }

    func show(_ route: AppRoute) {
        routes.append(route)
        if case .sheet(let sheet) = route { self.sheet = sheet }
    }

    func dismiss() {
        sheet = nil
        dismissals += 1
    }
    func open(_ url: URL) -> Bool {
        opened.append(url)
        return opens
    }
}
