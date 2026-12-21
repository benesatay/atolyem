import Foundation
import AtolyemKit

/// Kayıtları günde bir kez arşivin Git'e giren yedeğine yazar; gün arşivin makine durumunda da tutulur.
// İş kuralı: docs/memory-bank/filament-products.md (FG-06).
@MainActor final class RecordBackupWriter {
    private unowned let app: AppModel
    /// Bu açılışta yedeği alınan gün; arşiv her yenilemede sorulmaz.
    private var day = ""

    init(app: AppModel) { self.app = app }

    /// Yazılamayan yedek arşivi kapatmaz; hata o gün bir kez gösterilir.
    func run(now: Date = Date()) async {
        let today = Self.day(now)
        guard today != day, let backup = app.data.backup else { return }
        day = today
        do {
            let content = try backup.encoded()
            try await app.archive { try $0.backup(content, day: today) }
        } catch {
            app.feedback.show(error: "Kayıt yedeği arşive yazılamadı: " + ArchiveError.describe(error))
        }
    }

    static func day(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
