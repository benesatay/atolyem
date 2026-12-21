import AtolyemKit

extension PrinterSpool {
    /// Yazıcının bildirdiği marka ve tür; Studio profil adı bilinmediğinde gösterilir.
    var reportedName: String? {
        let parts = [tray_sub_brands, tray_type].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}
