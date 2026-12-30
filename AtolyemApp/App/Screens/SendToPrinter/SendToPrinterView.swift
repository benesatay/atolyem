import SwiftUI
import AtolyemKit

/// "Yazdır" onayı: sürümün plakaları görüntüleriyle, seçili plaka ve tahmini süre gösterilir; gönderim burada başlar.
struct SendToPrinterView: View {
    @ObservedObject var control: PrintControlModel
    let request: PrintControlModel.SendRequest
    let projectName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Yazdır").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text("\(projectName) · \(request.version.label)").foregroundStyle(.secondary)
            }
            PrintOptionsScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let plates = control.plates {
                        SendPlatesView(viewModel: plates, selected: control.plate, onSelect: request.plates.count > 1 && request.reprint?.slicePlate == nil ? { control.selectPlate($0) } : nil)
                    }
                    Form {
                        if let reprint = request.reprint {
                            LabeledContent("Yeniden basılan", value: reprint.plateTitle)
                        }
                        if request.plates.count > 1, request.reprint?.slicePlate == nil {
                            Picker("Plaka", selection: $control.plate) {
                                ForEach(request.plates, id: \.number) { plate in Text("Plaka \(plate.number)").tag(plate.number) }
                            }
                        } else {
                            LabeledContent("Plaka", value: "\(control.plate)")
                        }
                        LabeledContent("Tahmini süre", value: duration(control.selectedPlate?.seconds))
                        if let temperatures = control.temperatureSummary { LabeledContent("Sıcaklıklar", value: temperatures) }
                        Section("Bu plakada kullanılacak makaralar") {
                            ForEach(control.offeredFilaments) { spool in
                                Toggle("\(spool.brand) \(spool.material) · \(spool.color.isEmpty ? "Renk bilinmiyor" : spool.color) · \(spool.displayLabel)", isOn: Binding(get: { control.selectedFilamentIDs.contains(spool.id) }, set: { _ in control.toggleFilament(spool.id) }))
                            }
                            if let blocker = control.filamentBlocker {
                                Label(blocker, systemImage: "xmark.octagon").foregroundStyle(.red)
                            } else if control.offeredFilaments.isEmpty {
                                Text("Kullanılabilir makara yok. Önce envanteri ve bekleyen filament kontrollerini tamamla.")
                            }
                        }
                        if let mismatch = control.trayMismatch {
                            Label(mismatch, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                            Toggle("Takılı makara dosyanın profiline uygun", isOn: $control.trayAcknowledged)
                        }
                        if control.requiresFileRetryAcknowledgement {
                            Toggle("Önceki dosya reddedildi; doğrulanan dosyayla tekrar dene", isOn: $control.fileRetryAcknowledged)
                        }
                        Toggle("Tabla boş ve \(control.bedType ?? "doğru plaka") takılı", isOn: $control.bedReady)
                        Toggle("Bu plakaya ait doğru makaralar takılı", isOn: $control.filamentReady)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 12)
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(minHeight: 180, idealHeight: 450, maxHeight: 500)
            Label("Tabla boş ve doğru plaka takılı olsun; baskı hemen başlar.", systemImage: "exclamationmark.circle")
                .foregroundStyle(.secondary)
            if let failure = control.sendFailure {
                Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
            }
            if let transfer = control.transfer {
                VStack(alignment: .leading, spacing: 4) {
                    Text(control.sendPhase).font(.callout)
                    ProgressView(value: transfer.fraction)
                    Text(transfer.summary()).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            HStack {
                if control.working, control.transfer == nil { ProgressView(control.sendPhase).controlSize(.small) }
                Spacer()
                Button("Vazgeç") { control.cancelSend(presentationID: request.presentationID) }.disabled(control.working)
                Button("Yazdır") { Task { await control.confirmSend() } }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(control.working || !control.readinessConfirmed)
            }
        }
        .padding(24)
        .frame(width: 640)
        .interactiveDismissDisabled(control.working)
        .onDisappear { control.cancelSend(presentationID: request.presentationID) }
    }

    private func duration(_ seconds: Int?) -> String {
        guard let seconds else { return "Dosyada yok" }
        return Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated).locale(Locale(identifier: "tr_TR")))
    }
}

private struct PrintOptionsScrollView<Content: View>: NSViewRepresentable {
    @ViewBuilder let content: Content

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .legacy
        scroll.autohidesScrollers = false
        let document = NSHostingView(rootView: content)
        document.sizingOptions = [.intrinsicContentSize]
        document.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = document
        let clip = scroll.contentView
        NSLayoutConstraint.activate([
            document.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
            document.topAnchor.constraint(equalTo: clip.topAnchor),
            document.widthAnchor.constraint(equalTo: clip.widthAnchor)
        ])
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        (scroll.documentView as? NSHostingView<Content>)?.rootView = content
    }
}
