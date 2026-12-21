import SwiftUI
import UniformTypeIdentifiers
import AtolyemKit

struct PreparationView: View {
    @ObservedObject var viewModel: PreparationViewModel
    @ViewState private var choosingFile = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            GroupBox("1 · Model ve kaynak profil") {
                VStack(alignment: .leading) {
                    TextField("MakerWorld model bağlantısı", text: $viewModel.link)
                    TextField("Baskı profili kimliği", text: $viewModel.profileID)
                    TextField("Yerel dosyanın MakerWorld model bağlantısı", text: $viewModel.modelLink, prompt: Text("İsteğe bağlı"))
                    Picker("Arşiv projesi", selection: $viewModel.project) {
                        Text("Yeni proje").tag("")
                        ForEach(viewModel.projects) { Text($0.name).tag($0.id) }
                    }
                    if viewModel.project.isEmpty {
                        TextField("Proje kimliği (ornek_proje)", text: $viewModel.projectID)
                        TextField("Proje adı", text: $viewModel.title)
                    }
                    Text("MakerWorld dosyayı uygulamaya indirtmiyor. Model sayfasında giriş yapıp profili indir; Atölyem İndirilenler'de bu modelin 3MF'ini bulur. Bağlantısı olmayan bir 3MF için bağlantıyı boş bırakıp dosyayı elle seç.")
                        .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Button("Model sayfasını aç") { viewModel.openModelPage() }.disabled(viewModel.modelPage == nil)
                        Button(viewModel.localFile == nil ? "İndirilenler'de bul ve incele" : "Seçilen dosyayı incele") { Task { await viewModel.inspect() } }
                            .keyboardShortcut(.defaultAction)
                        Button("Dosyayı elle seç") { choosingFile = true }
                        if let file = viewModel.localFile { Text(file.lastPathComponent).foregroundStyle(.secondary) }
                    }
                }
                .disabled(viewModel.working || viewModel.source != nil)
            }
            if let source = viewModel.source, viewModel.prepared == nil {
                GroupBox("Model") { ModelDescriptionBox(info: source.info, fileName: source.fileName, otherDownloads: source.otherDownloads, layerStops: source.layerStops).frame(maxWidth: .infinity, alignment: .leading) }
            }
            if let source = viewModel.source, viewModel.prepared == nil {
                GroupBox("2 · Filament yuvaları") {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(source.slots) { slot in
                            VStack(alignment: .leading) {
                                Text("Yuva \(slot.id) · \(slot.material)").font(.headline)
                                Picker("Eldeki makara", selection: Binding(get: { viewModel.selected[slot.id] ?? "" }, set: { viewModel.selectFilament($0, slot: slot) })) {
                                    Text("Makara seç").tag("")
                                    ForEach(viewModel.options(for: slot)) { Text($0.choiceLabel).tag($0.id) }
                                }
                                Picker("A1 filament profili", selection: Binding(get: { viewModel.profiles[slot.id] ?? "" }, set: { viewModel.profiles[slot.id] = $0 })) {
                                    Text("Profil seç").tag("")
                                    ForEach(viewModel.profileNames(for: slot), id: \.self) { Text($0).tag($0) }
                                }
                                if viewModel.options(for: slot).isEmpty { Text("Uygun kullanılabilir makara yok. Envanteri güncelle veya bekleyen baskının kontrolünü tamamla.").foregroundStyle(.orange) }
                            }
                        }
                        if viewModel.plateNumbers.count > 1 {
                            Picker("Plaka", selection: $viewModel.plate) {
                                Text("Tüm plakalar").tag(Int?.none)
                                ForEach(source.plates, id: \.number) { plate in
                                    Text(plate.name.isEmpty ? "Plaka \(plate.number)" : "Plaka \(plate.number) · \(plate.name)").tag(Int?.some(plate.number))
                                }
                            }
                        }
                        Text("Parça ayarları ve destek boyası kaynak projeden korunur. A1 0.4 mm için \(viewModel.plate.map { "yalnız Plaka \($0)" } ?? "tüm plakalar") yeniden dilimlenir.")
                            .font(.caption).foregroundStyle(.secondary)
                    }.disabled(viewModel.working)
                }
                GroupBox("3 · Dilimleme ayarları") {
                    VStack(alignment: .leading, spacing: 12) {
                        SliceSettingsForm(settings: $viewModel.settings, embedded: source.settings, changed: viewModel.changedSettings)
                        Button("Dilimle ve arşivle") { Task { await viewModel.prepare() } }
                    }.disabled(viewModel.working)
                }
            }
            if let version = viewModel.prepared {
                GroupBox("4 · Baskıya hazır") {
                    VStack(alignment: .leading) {
                        Text(version.label)
                        ForEach(viewModel.plates, id: \.number) { PlateSummaryRow(plate: $0) }
                        ForEach(viewModel.filamentWarnings, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                        Text("Gönderimden önce basılacak plaka ve o plakada kullanılacak makaralar ayrıca teyit edilir.").foregroundStyle(.secondary)
                        Button("Baskı onayını aç") { Task { await viewModel.send() } }
                    }
                }
            }
            if viewModel.working { ProgressView("Hazırlanıyor…") }
            if let failure = viewModel.failure { Text(failure).foregroundStyle(.red).textSelection(.enabled) }
            Button("Yeni hazırlık") { viewModel.reset() }.disabled(viewModel.working)
        }
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [UTType(filenameExtension: "3mf") ?? .data]) { result in
            if case .success(let url) = result { viewModel.localFile = url }
        }
    }
}

/// Hazırlanan plakanın süre, ağırlık, katman ve sıcaklık özeti; bilinmeyen değer yazılmaz.
private struct PlateSummaryRow: View {
    let plate: SlicedPlateSummary
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(plate.name.isEmpty ? "Plaka \(plate.number)" : "Plaka \(plate.number) · \(plate.name)").font(.headline)
            Text(details.joined(separator: " · ")).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
    private var details: [String] {
        var parts = [plate.seconds.map { "\($0 / 60) dakika" } ?? "Süre yok"]
        if let grams = plate.grams { parts.append(grams.formatted(.number.precision(.fractionLength(0...1))) + " g") }
        if let layer = plate.layerHeight { parts.append(layer.formatted() + " mm katman") }
        let nozzle = Set(plate.nozzleTemperatures.values).sorted().map { "\($0)" }
        if !nozzle.isEmpty { parts.append("nozul " + nozzle.joined(separator: "/") + " °C") }
        if let bed = plate.bedTemperature { parts.append("tabla \(bed) °C") }
        parts.append(plate.bedType ?? "plaka tipi yok")
        parts.append(plate.printerModel == "N2S" ? "A1 kimliği var" : "A1 kimliği yok")
        return parts
    }
}
