import Foundation

/// Gezinmenin sahibi. View model karar verir, coordinator yürütür; SwiftUI router
/// uygular. View model'ler bu protokolü `weak` tutar, somut tipi görmez.
@MainActor protocol Coordinator<Route>: AnyObject {
    associatedtype Route
    /// Açık bir sheet varken başka bir sunum onun üstüne binmez.
    var isPresenting: Bool { get }
    func isPresenting(_ route: Route) -> Bool
    func show(_ route: Route)
    func dismiss()
    /// Bağlantıyı sistemin varsayılan uygulamasında açar; açılamadıysa `false`.
    @discardableResult func open(_ url: URL) -> Bool
}
