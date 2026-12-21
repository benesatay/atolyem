import SwiftUI
import AtolyemKit

struct FilamentFormView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: FilamentFormViewModel
    init(app: AppModel, editor: any FilamentEditor, filament: Filament?, template: Filament? = nil) {
        _model = StateObject(wrappedValue: FilamentFormViewModel(app: app, editor: editor, filament: filament, template: template))
    }
    var body: some View {
        VStack(spacing: 0) {
            Text(model.isEditing ? "Makarayı düzenle" : "Makara ekle")
                .font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading).padding([.horizontal, .top], 20)
            Form {
                SpoolFormFields(model: model.fields)
                Section("Baskı profili") {
                    Picker("Studio profili", selection: Binding(get: { model.profile }, set: { model.profile = $0 })) {
                        Text("Yok").tag("")
                        ForEach(model.profiles, id: \.id) { Text($0.name).tag($0.id) }
                    }
                }
            }.formStyle(.grouped)
            HStack {
                Spacer()
                Button("Vazgeç") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Kaydet") { Task { if await model.save() { dismiss() } } }
                    .keyboardShortcut(.defaultAction).disabled(!model.canSave)
            }.padding([.horizontal, .bottom], 20)
        }.frame(width: 480, height: 640).task { await model.loadProducts() }
    }
}
