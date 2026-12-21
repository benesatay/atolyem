import Foundation

/// Kayıt dinlemesi; `cancel` çağrılınca ya da nesne bırakılınca durur.
final class RecordListener {
    private var stop: (() -> Void)?

    init(stop: @escaping () -> Void) { self.stop = stop }

    func cancel() { stop?(); stop = nil }

    deinit { stop?() }
}
