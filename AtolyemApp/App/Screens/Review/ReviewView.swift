import SwiftUI
import AtolyemKit

struct ReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: ReviewViewModel

    init(job: PrintJob, app: AppModel) {
        _model = StateObject(wrappedValue: ReviewViewModel(job: job, app: app))
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text((model.isFailed || model.isCancelled) ? "Baskı yarıda kaldı" : "Beğendin mi?")
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text([model.title, model.detail].compactMap { $0 }.joined(separator: " · ")).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding([.horizontal, .top], 20)

            Form {
                if model.needsVersionChoice {
                    Section {
                        Picker("Basılan sürüm", selection: $model.version) {
                            Text("Bilinmiyor").tag("")
                            ForEach(model.versions) { version in
                                Text("\(version.project) / \(version.label)").tag(version.id)
                            }
                        }
                        if !model.version.isEmpty {
                            Toggle("Bu baskı seçtiğim dosyadan basıldı", isOn: $model.confirmed)
                        }
                    } footer: {
                        Text("Basılan dosya yazıcıdan alınamadı.").foregroundStyle(.secondary)
                    }
                }
                Section {
                    if model.asksForSource {
                        TextField("MakerWorld bağlantısı", text: $model.source, prompt: Text("İsteğe bağlı"))
                    }
                    TextField("Not", text: $model.note, prompt: Text("İsteğe bağlı"))
                } footer: {
                    if model.asksForSource {
                        Text("Bir kez gir; sonraki baskılar hatırlar.").foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                Button("Sonra") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if model.isFailed || model.isCancelled {
                    Button("Kaydet") { save(liked: false) }
                        .keyboardShortcut(.defaultAction)
                        .disabled(!model.canDislike)
                } else {
                    Button("Beğenmedim") { save(liked: false) }
                        .disabled(!model.canDislike)
                    Button("Beğendim") { save(liked: true) }
                        .keyboardShortcut(.defaultAction)
                        .disabled(!model.canLike)
                }
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 500, height: 400)

    }

    private func save(liked: Bool) {
        Task { if await model.save(liked: liked) { dismiss() } }
    }
}
