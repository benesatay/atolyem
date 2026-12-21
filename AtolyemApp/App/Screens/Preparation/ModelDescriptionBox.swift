import SwiftUI
import AtolyemKit

/// Tasarımcının model ve profil açıklaması; önerilen ayarlar buradan okunur, otomatik uygulanmaz.
struct ModelDescriptionBox: View {
    let info: PrintInfo
    let fileName: String
    var otherDownloads: [String] = []
    var layerStops: [Double] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(info.title.isEmpty ? fileName : info.title).font(.headline)
            Text([info.profileTitle, fileName].filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
            if !otherDownloads.isEmpty {
                Text("İndirilenler'de aynı modelin başka dosyaları da var; en yeni olan seçildi. Diğerleri: " + otherDownloads.joined(separator: ", "))
                    .font(.caption).foregroundStyle(.orange)
            }
            if !layerStops.isEmpty {
                Text("Dosyada katmana eklenmiş duraklatma ya da renk değişimi var (" + layerStops.map { String(format: "%.2f mm", $0) }.joined(separator: ", ")
                     + "). Atölyem'in dilimlediği dosyada bulunmayabilir; gerekiyorsa Studio'da dilimleyip içe aktarın.")
                    .font(.caption).foregroundStyle(.orange)
            }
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
