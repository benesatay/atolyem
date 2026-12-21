import SwiftUI
import AtolyemKit

struct BuildView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: BuildViewModel

    init(buildID: String, app: AppModel, control: PrintControlModel) {
        _model = StateObject(wrappedValue: BuildViewModel(buildID: buildID, app: app, control: control))
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(model.asksReview ? "Beğendin mi?" : model.title).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                if model.asksReview { Text(model.title).foregroundStyle(.secondary) }
                Text(model.summary).foregroundStyle(.secondary)
                if let latest = model.latest { Text(latest).font(.callout) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding([.horizontal, .top], 20)

            Form {
                if !model.unmatched.isEmpty {
                    Section {
                        ForEach(model.unmatched) { job in
                            Picker(model.attempt(job), selection: Binding(get: { 0 }, set: { plate in Task { await model.assign(job, plate: plate) } })) {
                                Text("Seç").tag(0)
                                ForEach(model.plates) { Text($0.plate.title).tag($0.plate.number) }
                            }
                        }
                    } header: {
                        Text("Bu baskı hangi tablaydı?")
                    } footer: {
                        Text("Dosyadaki parçalar işin tablalarına uymadı; bir kez seçmen yeter.").foregroundStyle(.secondary)
                    }
                }
                Section("Tablalar") {
                    ForEach(model.plates) { plate in
                        DisclosureGroup {
                            if plate.attempts.isEmpty { Text("Henüz basılmadı").foregroundStyle(.secondary) }
                            ForEach(plate.attempts) { Text(model.attempt($0)).font(.callout) }
                        } label: {
                            HStack {
                                HStack {
                                    Image(systemName: plate.status == .done ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(plate.status == .done ? .green : .secondary)
                                        .accessibilityHidden(true)
                                    Text(plate.plate.title)
                                    Spacer()
                                    Text(plate.status.title).foregroundStyle(.secondary)
                                }
                                .accessibilityElement(children: .combine)
                                if model.reprintVersion(plate) != nil {
                                    Button("Yeniden bas") { Task { await model.reprint(plate) } }
                                        .disabled(model.reprintBlocker != nil)
                                        .help(model.reprintBlocker ?? "\(plate.plate.title) bu işte yeniden basılır")
                                        .accessibilityLabel("\(plate.plate.title) yeniden bas")
                                }
                            }
                        }
                    }
                }
                if let verdict = model.verdict {
                    Section { LabeledContent("Değerlendirme", value: verdict) }
                }
            }
            .formStyle(.grouped)

            HStack {
                if model.sourceURL != nil { Button("MakerWorld sayfası") { model.openSource() } }
                Spacer()
                if model.asksReview {
                    Button("Sonra") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button("Beğenmedim") { review(liked: false) }.disabled(!model.canReview)
                    Button("Beğendim") { review(liked: true) }.keyboardShortcut(.defaultAction).disabled(!model.canReview)
                } else {
                    Button("Kapat") { dismiss() }.keyboardShortcut(.defaultAction)
                }
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 560, height: 560)
    }

    private func review(liked: Bool) {
        Task { if await model.review(liked: liked) { dismiss() } }
    }
}
