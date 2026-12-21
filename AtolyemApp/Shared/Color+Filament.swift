import SwiftUI

extension Color {
    /// Arşivdeki `RRGGBB` ya da yazıcının bildirdiği `RRGGBBAA`.
    init?(filamentHex hex: String) {
        guard [6, 8].contains(hex.count), hex.allSatisfy(\.isHexDigit), let value = UInt32(hex, radix: 16) else { return nil }
        let rgba = hex.count == 6 ? value << 8 | 0xFF : value
        self.init(.sRGB, red: Double(rgba >> 24 & 0xFF) / 255, green: Double(rgba >> 16 & 0xFF) / 255,
                  blue: Double(rgba >> 8 & 0xFF) / 255, opacity: Double(rgba & 0xFF) / 255)
    }
    var filamentHex: String? {
        let color = resolve(in: EnvironmentValues())
        let channels = [color.red, color.green, color.blue].map { Int((min(1, max(0, $0)) * 255).rounded()) }
        return channels.map { String(format: "%02X", $0) }.joined()
    }
}
