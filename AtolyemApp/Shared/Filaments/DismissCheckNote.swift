import SwiftUI

/// Kapat düğmesinin ne yaptığı; kalıcı olduğu için düğmenin yanında yazılır (FB-05).
struct DismissCheckNote: View {
    var body: some View {
        Text("Makarayı hatırlamıyorsan Kapat'ı seç: bu baskı bir daha sorulmaz, makarası bilinmiyor olarak kalır ve hiçbir makaraya bitti ya da bitmedi yazılmaz.")
            .font(.caption).foregroundStyle(.secondary)
    }
}
