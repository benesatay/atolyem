import SwiftUI
import AtolyemKit

/// Tasarımcının model ve profil açıklaması; önerilen ayarlar buradan okunur, otomatik uygulanmaz.
struct ModelDescriptionBox: View {
    let info: PrintInfo
    let fileName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(info.title.isEmpty ? fileName : info.title).font(.headline)
            Text([info.profileTitle, fileName].filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
            if !info.profileDescription.isEmpty { Text(info.profileDescription).textSelection(.enabled) }
            if info.description.isEmpty {
                Text("Dosyada model açıklaması yok.").foregroundStyle(.secondary)
            } else {
                ScrollView { Text(info.description).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                    .frame(maxHeight: 180)
            }
        }
    }
}
