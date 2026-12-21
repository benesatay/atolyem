import Foundation

/// İzin verilmeyen klasörde `projects/` görünmez ve kitin "projects klasörünü içermeli" hatası yanlış yere yönlendirir;
/// arşiv açılamayınca kökün neden okunamadığı buradan anlatılır.
enum ArchiveAccess {
    /// Sistem Ayarları → Gizlilik ve Güvenlik → Dosyalar ve Klasörler.
    static let filesAndFoldersSettings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders")!

    /// Kök okunabiliyorsa `nil`; izin yüzünden okunamıyorsa kullanıcıya gösterilecek hata.
    static func failure(root: String, home: String = NSHomeDirectory()) -> AppFailure? {
        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: root)
            return nil
        } catch {
            return failure(for: error, root: root, home: home)
        }
    }

    /// macOS gizlilik reddi `EPERM`, klasörün kendi izni `EACCES` döner.
    static func failure(for error: Error, root: String, home: String) -> AppFailure? {
        guard let underlying = (error as NSError).userInfo[NSUnderlyingErrorKey] as? NSError,
              underlying.domain == NSPOSIXErrorDomain else { return nil }
        switch underlying.code {
        case Int(EPERM):
            return AppFailure(message: "macOS, Atölyem’in arşiv klasörüne erişimini engelliyor. Sistem Ayarları → Gizlilik ve Güvenlik → "
                + "Dosyalar ve Klasörler’de Atölyem’in altındaki \(protectedFolder(root: root, home: home)) seçeneğini açın, sonra Yeniden dene’ye basın.",
                settings: filesAndFoldersSettings)
        case Int(EACCES):
            return AppFailure(message: "Arşiv klasörünü okuma izniniz yok. Finder’da klasörün Bilgi Al → Paylaşma ve İzinler bölümünü kontrol edin.")
        default:
            return nil
        }
    }

    /// Dosyalar ve Klasörler listesinde arşivi kapsayan satır.
    static func protectedFolder(root: String, home: String) -> String {
        let folders = [("Desktop", "Masaüstü"), ("Documents", "Belgeler"), ("Downloads", "İndirilenler")]
        return folders.first { root == home + "/" + $0.0 || root.hasPrefix(home + "/" + $0.0 + "/") }?.1 ?? "arşivin bulunduğu klasör"
    }
}
