import Foundation
@testable import Atolyem

/// Gezinme isteklerini kaydeder; `open` sonucu `opens` ile belirlenir.
@MainActor final class FakeCoordinator: Coordinator {
    private(set) var routes: [AppRoute] = []
    private(set) var dismissals = 0
    private(set) var opened: [URL] = []
    var isPresenting = false
    var opens = true

    func show(_ route: AppRoute) { routes.append(route) }
    func dismiss() { dismissals += 1 }
    func open(_ url: URL) -> Bool {
        opened.append(url)
        return opens
    }
}
