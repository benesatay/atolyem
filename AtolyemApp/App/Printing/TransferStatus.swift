import Foundation

/// Yazıcıyla süren bir dosya aktarımının ilerlemesi: bayt sayısı, ortalama hız ve kalan süre.
struct TransferStatus: Equatable {
    let total: UInt64
    let startedAt: Date
    private(set) var bytes: UInt64 = 0

    init(total: UInt64, startedAt: Date = Date()) {
        self.total = total
        self.startedAt = startedAt
    }

    var fraction: Double { total == 0 ? 0 : min(1, Double(bytes) / Double(total)) }

    /// Bildirimler sırasız gelebilir; sayaç geri gitmez.
    mutating func advance(to bytes: UInt64) {
        self.bytes = max(self.bytes, bytes)
    }

    /// Hız ve kalan süre ilk saniyeden sonra yazılır; o zamana dek ölçü güvenilmez.
    func summary(now: Date = Date()) -> String {
        let sizes = "\(Self.size(bytes)) / \(Self.size(total))"
        let elapsed = now.timeIntervalSince(startedAt)
        guard elapsed >= 1, bytes > 0 else { return sizes }
        let speed = Double(bytes) / elapsed
        let remaining = Double(total - min(bytes, total)) / speed
        let left = Duration.seconds(remaining.rounded(.up)).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated).locale(Locale(identifier: "tr_TR")))
        return "\(sizes) · \(Self.size(UInt64(speed)))/sn · \(left) kaldı"
    }

    private static func size(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}
