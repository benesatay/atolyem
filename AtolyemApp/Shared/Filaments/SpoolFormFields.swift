import SwiftUI
import AtolyemKit

struct SpoolFormFields: View {
    @ObservedObject var model: SpoolFormModel
    var body: some View {
        Section("Ürün") {
            Picker("Ürün", selection: Binding(get: { model.productID }, set: model.selectProduct)) {
                Text("Yeni ürün…").tag("")
                ForEach(model.products) { Text($0.title).tag($0.id) }
            }
            if model.productID.isEmpty {
                TextField("Marka", text: $model.draft.brand)
                TextField("Malzeme / ürün", text: $model.draft.material)
            }
        }
        Section("Renk") {
            if !model.colors.isEmpty {
                Picker("Renk", selection: Binding(get: { model.colorID }, set: model.selectColor)) {
                    Text("Yeni renk…").tag("")
                    ForEach(model.colors) { Text($0.name).tag($0.id) }
                }
            }
            TextField("Renk adı", text: $model.draft.color, prompt: Text("Örn. White, Silver, Rainbow"))
            Picker("Görünüm", selection: $model.draft.colorStyle) {
                ForEach(FilamentColorStyle.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            if model.draft.colorStyle == .solid {
                ColorPicker("Renk örneği", selection: Binding(get: { Color(filamentHex: model.draft.hex) ?? .gray }, set: { if let hex = $0.filamentHex { model.draft.hex = hex } }), supportsOpacity: false)
            }
        }
        Section {
            LimitField(title: "Nozul en az (°C)", value: $model.draft.limits.nozzleMin)
            LimitField(title: "Nozul en çok (°C)", value: $model.draft.limits.nozzleMax)
            LimitField(title: "Tabla en az (°C)", value: $model.draft.limits.bedMin)
            LimitField(title: "Tabla en çok (°C)", value: $model.draft.limits.bedMax)
        } header: {
            Text("Üretici sıcaklık aralığı")
        } footer: {
            Text("Ürün sayfasındaki ya da teknik veri sayfasındaki aralık. Baskıya giden dosyanın sıcaklıkları bununla denetlenir.")
        }
        Section {
            TextField("Makara adı", text: $model.draft.label, prompt: Text("İsteğe bağlı"))
            Picker("Durum", selection: $model.draft.status) {
                ForEach(model.statuses, id: \.self) { Text($0.title).tag($0) }
            }
            TextField("Kalan (g)", value: Binding(get: { model.draft.remaining }, set: model.setRemaining), format: .number, prompt: Text("Bilinmiyor"))
        } header: {
            Text("Fiziksel makara")
        } footer: {
            Text(model.draft.remainingApprox ? "Kalan yaklaşık: bir baskının gramı düşülemedi. Makarayı tartıp düzeltebilirsin."
                 : "Her baskının gramı bitince buradan düşülür.")
        }
    }
}

private struct LimitField: View {
    let title: String
    @Binding var value: Int?
    var body: some View {
        TextField(title, value: $value, format: .number, prompt: Text("Boş"))
    }
}
