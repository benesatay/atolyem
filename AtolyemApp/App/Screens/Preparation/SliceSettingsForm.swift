import SwiftUI
import AtolyemKit

/// Dilimleme ayarları; değiştirilen alanın yanında 3MF'teki değer yazar.
struct SliceSettingsForm: View {
    @Binding var settings: SliceSettings
    let embedded: SliceSettings
    let changed: Set<String>

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            row("layer_height", embedded: SliceSettings.layerTitle(embedded.layerHeight)) {
                Picker("Katman yüksekliği", selection: $settings.layerHeight) {
                    ForEach(Array(Set(SliceSettings.layerChoices + [embedded.layerHeight])).sorted(), id: \.self) { Text(SliceSettings.layerTitle($0)).tag($0) }
                }
            }
            row("wall_loops", embedded: "\(embedded.wallLoops)") {
                Stepper("Duvar: \(settings.wallLoops)", value: $settings.wallLoops, in: SliceSettings.wallLoopRange)
            }
            row("sparse_infill_density", embedded: "%\(embedded.infillPercent)") {
                Picker("Dolgu", selection: $settings.infillPercent) {
                    ForEach(Array(Set(SliceSettings.infillChoices + [embedded.infillPercent])).sorted(), id: \.self) { Text("%\($0)").tag($0) }
                }
            }
            row("enable_support", embedded: embedded.support ? "Açık" : "Kapalı") {
                Toggle("Destek", isOn: $settings.support)
            }
            row("brim_type", embedded: embedded.brim.title) {
                Picker("Brim", selection: $settings.brim) {
                    ForEach(SliceSettings.Brim.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            row("seam_slope_type", embedded: embedded.seamSlope.title) {
                Picker("Dikiş eğimi", selection: $settings.seamSlope) {
                    ForEach(SliceSettings.SeamSlope.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            row("reduce_crossing_wall", embedded: embedded.avoidCrossingWalls ? "Açık" : "Kapalı") {
                Toggle("Duvarları geçmekten kaçın", isOn: $settings.avoidCrossingWalls)
            }
            Text(changed.isEmpty ? "Ayarlar 3MF'teki gibi; Studio dosyanın kendi ayarlarıyla dilimler." : "Yalnız değiştirdiğin ayarlar uygulanır; diğerleri 3MF'teki gibi kalır.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func row(_ key: String, embedded: String, @ViewBuilder control: () -> some View) -> some View {
        HStack {
            control()
            if changed.contains(key) { Text("3MF: \(embedded)").font(.caption).foregroundStyle(.secondary) }
        }
    }
}
