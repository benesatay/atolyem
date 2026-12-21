import SwiftUI
import AtolyemKit

struct FilamentCheckView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: FilamentCheckViewModel
    init(job: PrintJob, app: AppModel) {
        _model = StateObject(wrappedValue: FilamentCheckViewModel(job: job, app: app))
    }
    var body: some View {
        VStack {
            Text("Filament kontrolü").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Text("Baskı değerlendirmesinden bağımsızdır.").foregroundStyle(.secondary)
            if !model.filamentsLoaded && model.filamentFailure == nil { ProgressView("Makara bilgileri yükleniyor") }
            Form {
                if let print = model.checkedPrint {
                    Section("Sorulan baskı") {
                        CheckedPrintRows(print: print)
                        if let plate = model.slicedPlate {
                            PlateGalleryView(viewModel: plate, imageSize: 96)
                        }
                    }
                }
                if model.filamentsLoaded {
                    Section("Baskıda takılı makara") {
                        ReportedSpoolRow(name: model.reportedName, hex: model.reportedHex)
                        if let plan = model.plan, plan.needsChoice, model.checkPending {
                            Picker("Makara", selection: Binding(get: { model.selectedSpoolID }, set: { model.selectSpool($0) })) {
                                Text("Seç").tag("")
                                ForEach(plan.candidates) { spool in
                                    Text(spool.choiceLabel).tag(spool.id)
                                }
                            }
                            if plan.candidates.isEmpty { Text("Kullanılabilir makara yok; Filamentlerim'den makara ekle.").foregroundStyle(.secondary) }
                        }
                    }
                }
                if model.checkPending {
                    FilamentCheckFields(drafts: $model.filamentDrafts)
                    Section { DismissCheckNote() }
                }
                if let failure = model.filamentFailure {
                    Text(failure).foregroundStyle(.red)
                    Button("Yeniden dene") { Task { await model.loadFilaments() } }
                }
            }.formStyle(.grouped)
            HStack {
                Button("Sonra") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Kapat") { Task { if await model.dismissCheck() { dismiss() } } }
                    .disabled(!model.canDismissCheck || model.isBusy)
                    .accessibilityHint("Makarayı hatırlamıyorsan bu baskıyı bir daha sormaz")
                Spacer()
                Button("Kaydet") { Task { if await model.saveFilaments() { dismiss() } } }
                    .disabled(!model.filamentCheckReady || model.isBusy)
            }.padding()
        }.padding(.top).frame(width: 540, height: 680)
            .task { await model.loadFilaments() }
    }
}
