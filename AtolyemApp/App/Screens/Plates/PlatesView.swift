import SwiftUI
import AtolyemKit

struct PlatesView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: PlatesViewModel

    init(version: ArchiveVersion, app: AppModel) {
        _model = StateObject(wrappedValue: PlatesViewModel(version: version, app: app))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(model.title).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text("\(model.subtitle) · plakalar").foregroundStyle(.secondary)
            }
            if model.modelPlates.count > 1 {
                Picker("Plaka", selection: Binding(get: { model.selectedPlate ?? model.modelPlates[0] }, set: { model.select($0) })) {
                    ForEach(model.modelPlates, id: \.self) { Text("Plaka \($0)").tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
            if model.hasLayers || model.modelPlates.isEmpty {
                PlateGalleryView(viewModel: model.gallery, selected: model.selectedPlate, selectionLabel: "Önizlemede", selectionHint: "Plakayı önizlemede gösterir",
                                 imageSize: 130) { model.select($0) }
            }
            if model.hasLayers {
                Picker("Önizleme", selection: Binding(get: { model.mode }, set: { model.setMode($0) })) {
                    ForEach(PlatesViewModel.Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            if model.mode == .layers, model.hasLayers {
                ToolpathPreviewView(viewModel: model.preview, height: 440)
            } else {
                ModelPreviewView(viewModel: model.model, height: 440)
            }
            HStack {
                Spacer()
                Button("Kapat") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(24)
        .frame(width: 860)
        .task { await model.start() }
    }
}
