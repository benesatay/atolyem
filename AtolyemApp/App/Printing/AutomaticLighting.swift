import Foundation
import Combine
import CoreGraphics
import AtolyemKit

@MainActor final class AutomaticLighting: ObservableObject {
    private enum Phase: Equatable {
        case waiting, requesting, automatic, protected
    }

    private static let key = "automaticLighting"
    private weak var app: AppModel?
    var now: () -> Date
    @Published private(set) var enabled: Bool
    private var phase = Phase.waiting
    private var darkFrames = 0
    private var serial = ""
    private var active = false
    private var sawOn = false
    private var request: Task<Void, Never>?

    init(app: AppModel, now: @escaping () -> Date = Date.init) {
        self.app = app
        self.now = now
        enabled = app.defaults.object(forKey: Self.key) as? Bool ?? true
    }

    deinit { request?.cancel() }

    func setEnabled(_ value: Bool) {
        enabled = value
        app?.defaults.set(value, forKey: Self.key)
        darkFrames = 0
        if let app { update(app.monitor, cameraOpen: app.camera.isOpen) }
    }

    func manualChange() {
        guard active || phase == .requesting || request != nil else { return }
        reset()
        phase = .protected
    }

    private func reset() {
        request?.cancel()
        request = nil
        phase = .waiting
        sawOn = false
        darkFrames = 0
    }

    func update(_ monitor: MonitorState, cameraOpen: Bool, frame: CGImage? = nil) {
        guard let app, monitor.status == .connected, !monitor.stale, let state = monitor.data.gcode_state else {
            darkFrames = 0
            return
        }
        if serial != app.connectedSerial {
            serial = app.connectedSerial
            active = false
            reset()
        }
        let light = monitor.data.chamberLight
        if JobState.sendable.contains(state) {
            active = false
            if light == .on { sawOn = true }
            if phase == .requesting { return }
            if phase == .automatic {
                guard light == .on || (light == .off && sawOn) else { return }
                reset()
                if light == .on { send(false, app: app) }
            } else if request == nil { reset() }
            return
        }
        guard JobState.stoppable.contains(state) else { return }
        if !active {
            reset()
            active = true
        }
        if light == .on {
            sawOn = true
            if phase == .waiting { phase = .protected }
        } else if light == .off, sawOn {
            manualChange()
        }
        guard cameraOpen, enabled, phase == .waiting, light == .off else {
            darkFrames = 0
            return
        }
        let hour = Calendar.current.component(.hour, from: now())
        if (7..<19).contains(hour) {
            guard let frame else { return }
            darkFrames = Self.isDark(frame) ? darkFrames + 1 : 0
            guard darkFrames >= 3 else { return }
        }
        phase = .requesting
        send(true, app: app)
    }

    private func send(_ on: Bool, app: AppModel) {
        guard let channel = app.channel else { return }
        let session = app.printerSession
        request = Task { [weak self, weak app] in
            guard let self, let app, !Task.isCancelled else { return }
            guard session == app.printerSession, app.monitor.status == .connected, !app.monitor.stale else {
                request = nil
                phase = on ? .waiting : .automatic
                return
            }
            if !on && (active || app.report.chamberLight != .on) {
                request = nil
                return
            }
            if on && (!enabled || !active || !app.camera.isOpen || app.report.chamberLight != .off) {
                phase = app.report.chamberLight == .on ? .protected : .waiting
                request = nil
                return
            }
            do {
                try await channel.send(.chamberLight(on: on))
                guard !Task.isCancelled else { return }
                request = nil
                if on {
                    phase = .automatic
                    update(app.monitor, cameraOpen: app.camera.isOpen)
                }
            } catch {
                guard !Task.isCancelled else { return }
                request = nil
                phase = .protected
                if session == app.printerSession {
                    app.feedback.showToast(PrintControlModel.describe(error), info: true)
                }
            }
        }
    }

    private static func isDark(_ image: CGImage) -> Bool {
        let size = 32
        guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let data = context.data else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
        let samples = UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: size * size)
        return samples.reduce(0) { $0 + Int($1) } < samples.count * 64
    }
}
