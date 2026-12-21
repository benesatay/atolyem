import SwiftUI

/// Bir baskının düzenlenebilir projesini ve dilimlenmiş dosyasını bir projenin yeni sürümü olarak arşivler.
struct ImportVersionView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: ImportVersionViewModel

    init(app: AppModel) {
        _model = StateObject(wrappedValue: ImportVersionViewModel(app: app))
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Dosya ekle").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text("Studio projesini ve dilimlenmiş dosyasını birlikte arşivle.").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding([.horizontal, .top], 20)

            Form {
                Section("Proje") {
                    Picker("Proje", selection: $model.project) {
                        ForEach(model.projects) { project in Text(project.name).tag(project.id) }
                        if !model.projects.isEmpty { Divider() }
                        Text("Yeni proje…").tag(ImportVersionViewModel.newProjectTag)
                    }
                    if model.isNewProject {
                        TextField("Proje adı", text: $model.newProjectName, prompt: Text("Örn. Kedi kapısı tutucu"))
                        if !model.newProjectID.isEmpty {
                            LabeledContent("Klasör", value: "projects/\(model.newProjectID)").foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    FileRow(title: "Proje dosyası", hint: ".3mf", fileName: model.modelFileName) {
                        if let path = FilePanels.choosePrintFile() { model.useModelFile(path) }
                    }
                    FileRow(title: "Dilimlenmiş dosya", hint: ".gcode.3mf", fileName: model.slicedFileName) {
                        if let path = FilePanels.choosePrintFile(sliced: true) { model.useSlicedFile(path); Task { await model.checkFilaments() } }
                    }
                    ForEach(model.filamentFindings, id: \.self) { finding in
                        Label(finding.message, systemImage: finding.severity == .blocking ? "xmark.octagon" : "exclamationmark.triangle")
                            .foregroundStyle(finding.severity == .blocking ? .red : .orange)
                    }
                    Toggle("İki dosya da aynı baskıya ait", isOn: $model.confirmed)
                } header: {
                    Text("Dosyalar")
                }
                Section("Ayrıntılar") {
                    TextField("Varyant", text: $model.variant)
                    TextField("MakerWorld bağlantısı", text: $model.source, prompt: Text("İsteğe bağlı"))
                    TextField("Not", text: $model.note, prompt: Text("İsteğe bağlı"))
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Vazgeç") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Kaydet") { Task { if await model.save() { dismiss() } } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.canSave)
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 520, height: 600)
    }
}

/// Seçilen dosyanın adını ya da beklenen uzantıyı gösteren satır.
private struct FileRow: View {
    let title: String
    let hint: String
    let fileName: String?
    let choose: () -> Void

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                Text(fileName ?? hint)
                    .foregroundStyle(fileName == nil ? .secondary : .primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Button("Seç…", action: choose)
                    .accessibilityLabel("\(title) seç")
            }
        }
    }
}
