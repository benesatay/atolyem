import Foundation
import AtolyemKit

/// Yazıcı bilgileri, sertifika eşlemesi ve bağlantı. IP ve seri `defaults`'ta; erişim kodu ve eşlenen sertifika özeti
/// (`pin:<ip>:<seri>`) yalnız Anahtar Zinciri'nde tutulur. Özet UserDefaults'ta olsaydı aynı kullanıcıyla çalışan herhangi bir
/// süreç onu değiştirip bağlantıyı ve erişim kodunu başka bir cihaza yöneltebilirdi.
@MainActor final class ConnectionViewModel: ScreenModel {
    @Published var ip: String { didSet { defaults.set(ip, forKey: "printerIP"); readStoredCode() } }
    @Published var serial: String { didSet { defaults.set(serial, forKey: "printerSerial"); readStoredCode() } }
    @Published var code = ""
    /// Bu IP ve seri için Anahtar Zinciri'nde kod var mı; alan ve silme düğmesi buna göre çizilir.
    @Published private(set) var hasStoredCode = false
    /// Bu IP ve seri için eşlenmiş sertifika özeti; eşlenmemişse boş.
    @Published private(set) var storedPin = ""
    @Published private(set) var inspectedPin = ""
    @Published private(set) var showPairing = false
    private var inspectedIP = ""
    private let defaults: UserDefaults
    private let storedCode: (String) -> String?
    private let deleteCode: (String) -> Void
    private let readPin: (String) -> String?
    private let writePin: (String, String) throws -> Void

    init(app: AppModel, coordinator: (any Coordinator<AppRoute>)? = nil, defaults: UserDefaults = .standard,
         storedCode: @escaping (String) -> String? = { Secrets.get(account: $0) },
         deleteCode: @escaping (String) -> Void = { Secrets.delete(account: $0) },
         readPin: @escaping (String) -> String? = { Secrets.get(account: $0, service: Secrets.pinService) },
         writePin: @escaping (String, String) throws -> Void = { try Secrets.set($0, account: $1, service: Secrets.pinService) }) {
        self.defaults = defaults
        self.storedCode = storedCode
        self.deleteCode = deleteCode
        self.readPin = readPin
        self.writePin = writePin
        ip = defaults.string(forKey: "printerIP") ?? ""
        serial = defaults.string(forKey: "printerSerial") ?? ""
        super.init(app: app, coordinator: coordinator)
        readStoredCode()
    }

    // MARK: - Türetilmiş durum

    private var pinAccount: String { "pin:" + ip + ":" + serial }
    private var credentialAccount: String { ip + ":" + serial }
    var isPaired: Bool { !storedPin.isEmpty }
    var connection: String { app.connection }
    var monitorError: String? { app.monitor.error.isEmpty ? nil : app.monitor.error }
    /// Bağlantıyı macOS'un Yerel Ağ izni kestiyse hatanın yanında o ayarı açan düğme çıkar.
    var monitorErrorSettings: URL? {
        app.monitor.error == PrinterError.localNetworkDenied.errorDescription ? ExternalLinks.localNetworkSettings : nil
    }
    var isConnectedOrConnecting: Bool { [.connected, .connecting].contains(app.monitor.status) }
    var canInspect: Bool { !isBusy && !ip.isEmpty && !serial.isEmpty }
    var canConnect: Bool { !isBusy && isPaired }

    // MARK: - Eşleme

    func inspect() async {
        inspectedPin = ""
        inspectedIP = ""
        let ip = ip, serial = serial
        await app.whileBusy {
            do {
                try await PrinterNetworkProbe.check(ip)
            } catch {
                app.feedback.show(error: error.localizedDescription, settings: (error as? AppFailure)?.settings)
                return
            }
            do {
                inspectedPin = try await PrinterCertificate.inspect(ip, serial: serial).sha256
                inspectedIP = ip
                showPairing = true
            } catch {
                show(error: error.localizedDescription)
            }
        }
    }

    func acceptPin() {
        guard inspectedIP == ip, !inspectedPin.isEmpty, !serial.isEmpty else { return }
        do {
            try writePin(inspectedPin, pinAccount)
        } catch {
            return show(error: error.localizedDescription)
        }
        readStoredCode()
        inspectedPin = ""
        showPairing = false
        showToast("Yazıcı eşlendi")
    }

    func cancelPairing() {
        inspectedPin = ""
        showPairing = false
    }

    // MARK: - Bağlantı

    func connect() {
        guard isPaired else { return show(error: "Önce sertifikayı okuyup cihazla eşleyin.") }
        let secret = code.isEmpty ? storedCode(credentialAccount) ?? "" : code
        guard !secret.isEmpty else { return show(error: "Erişim kodunu yerel alana girin.") }
        if app.connect(ip: ip, serial: serial, secret: secret, pin: storedPin) {
            code = ""
            readStoredCode()
        }
    }

    /// Açılışta eşlenmiş ve erişim kodu kayıtlı yazıcıya bağlanır; uygulama kapalıyken biten baskı böylece kaçmaz.
    /// Eşleme ya da kod yoksa sessiz kalır, kullanıcı ilk bağlantıyı yine bu ekrandan kurar.
    func connectSaved() {
        guard app.monitor.status == .disconnected, isPaired, let secret = storedCode(credentialAccount), !secret.isEmpty else { return }
        app.connect(ip: ip, serial: serial, secret: secret, pin: storedPin)
    }

    func disconnect() { app.disconnect() }

    func openMonitorErrorSettings() {
        guard let url = monitorErrorSettings else { return }
        if coordinator?.open(url) != true { show(error: "Sistem Ayarları açılamadı. Gizlilik ve Güvenlik → Yerel Ağ'dan Atölyem'i aç.") }
    }

    /// Silme sonucu Anahtar Zinciri'nden yeniden okunarak söylenir.
    /// Kodsuz kalan bağlantı dosya aktaramaz; kesilir.
    func forgetStoredCode() {
        app.disconnect()
        deleteCode(credentialAccount)
        code = ""
        readStoredCode()
        if hasStoredCode {
            show(error: "Kayıtlı erişim kodu silinemedi. Anahtar Zinciri Erişimi'nde local.atolyem.printer kaydını sil.")
        } else {
            showToast("Kayıtlı erişim kodu silindi")
        }
    }

    /// Kod ve sertifika özeti IP ya da seri değişince Anahtar Zinciri'nden yeniden okunur.
    private func readStoredCode() {
        hasStoredCode = storedCode(credentialAccount) != nil
        storedPin = readPin(pinAccount) ?? ""
    }
}
