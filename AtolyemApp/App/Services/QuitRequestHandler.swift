import AppKit

/// Dışarıdan gelen kapatma isteğini (Dock, oturum kapatma, paket yenileme) karşılar. AppKit açık sheet varken isteği
/// reddeder; baskı ve filament sheet'leri açılışta kendiliğinden açılır.
@MainActor final class QuitRequestHandler: NSObject {
    // NSAppleEventManager işleyiciyi tutmaz.
    private static var current: QuitRequestHandler?

    private let isWorking: () -> Bool
    private let closeSheets: () -> Void

    private init(isWorking: @escaping () -> Bool, closeSheets: @escaping () -> Void) {
        self.isWorking = isWorking
        self.closeSheets = closeSheets
    }

    static func install(isWorking: @escaping () -> Bool, closeSheets: @escaping () -> Void) {
        let handler = QuitRequestHandler(isWorking: isWorking, closeSheets: closeSheets)
        current = handler
        NSAppleEventManager.shared().setEventHandler(handler, andSelector: #selector(handleQuit(_:reply:)),
                                                     forEventClass: AEEventClass(kCoreEventClass), andEventID: AEEventID(kAEQuitApplication))
    }

    @objc private func handleQuit(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        // Yazıcıya gönderim ya da arşiv işlemi yarıda kesilmez; istek AppKit'teki gibi reddedilir.
        guard !isWorking() else {
            reply.setParam(NSAppleEventDescriptor(int32: Int32(userCanceledErr)), forKeyword: keyErrorNumber)
            return
        }
        closeSheets()
        for window in NSApp.windows { if let sheet = window.attachedSheet { window.endSheet(sheet) } }
        DispatchQueue.main.async { NSApp.terminate(nil) }
    }
}
