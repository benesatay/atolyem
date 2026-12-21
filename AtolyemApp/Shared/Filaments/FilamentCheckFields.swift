import SwiftUI

struct FilamentCheckFields: View {
    @Binding var drafts: [FilamentCheckDraft]
    var body: some View {
        ForEach($drafts) { $draft in
            Section(draft.name) {
                Picker("Makara durumu", selection: $draft.empty) {
                    Text("Seç").tag(nil as Bool?)
                    Text("Bitmedi").tag(false as Bool?)
                    Text("Bitti").tag(true as Bool?)
                }
                TextField("Renk (zorunlu)", text: $draft.color)
                if draft.color.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("Bu makaranın rengini bir kez gir; sonraki baskılarda dolu gelir.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}
