import Foundation

/// Baskı sırasında kaydedilen kamera kareleri: her baskı başlangıç zamanıyla adlanan bir klasördür, kare adı baskının
/// başından beri geçen saniyedir. Adlar yazıcıya ait bilgi taşımaz; kareler arşive ve kayıt dosyasına girmez.
actor CameraFrameStore {
    static let defaultRoot = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Atolyem/camera-frames")
    /// A1 karesi ~130 KB; beş saatlik baskı 10 sn aralıkla ~250 MB tutar.
    static let defaultLimit: Int64 = 2_000_000_000

    let root: URL
    private let limit: Int64
    private var prepared: Set<String> = []
    private let names: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd-HHmmss"
        return format
    }()

    init(root: URL = CameraFrameStore.defaultRoot, limit: Int64 = CameraFrameStore.defaultLimit) {
        self.root = root
        self.limit = limit
    }

    /// Baskının ilk karesi klasörü açar ve sınırı aşan en eski baskıların klasörünü siler.
    /// Yazılamayan kare atlanır; kayıt baskıyı ya da kamera görüntüsünü durdurmaz.
    func write(_ jpeg: Data, started: Date, at time: Date) {
        let session = names.string(from: started)
        let folder = root.appendingPathComponent(session, isDirectory: true)
        if !prepared.contains(session) {
            guard (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil else { return }
            prepared.insert(session)
            prune(keeping: session)
        }
        let second = max(0, Int(time.timeIntervalSince(started)))
        try? jpeg.write(to: folder.appendingPathComponent(String(format: "%06d.jpg", second)), options: .atomic)
    }

    /// Klasör adları zamana göre sıralanır; süren baskının klasörü silinmez.
    private func prune(keeping current: String) {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { return }
        var sessions = names.filter { $0 != current && !$0.hasPrefix(".") }.sorted().map { name in
            let url = root.appendingPathComponent(name, isDirectory: true)
            return (url: url, size: size(of: url))
        }
        var total = sessions.reduce(Int64(0)) { $0 + $1.size }
        while total > limit, !sessions.isEmpty {
            let oldest = sessions.removeFirst()
            try? FileManager.default.removeItem(at: oldest.url)
            total -= oldest.size
        }
    }

    private func size(of folder: URL) -> Int64 {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(Int64(0)) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }
}
