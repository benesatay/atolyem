import SwiftUI
import AtolyemKit

struct VersionInspection: View {
    typealias Model = VersionInspectionViewModel
    @ObservedObject var row: VersionRowViewModel
    let siblings: [VersionRowViewModel]
    @ObservedObject var preparation: PreparationViewModel
    @StateObject private var model: Model

    init(row: VersionRowViewModel, siblings: [VersionRowViewModel], preparation: PreparationViewModel) {
        self.row = row
        self.siblings = siblings
        self.preparation = preparation
        _model = StateObject(wrappedValue: Model(row: row, siblings: siblings))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(row.projectName).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            HStack {
                Text(VersionBrowser.badge(row.version)).foregroundStyle(.blue).bold()
                Text(VersionBrowser.subtitle(row.version))
                Text(ArchiveDate.dateTime(row.version.created)).foregroundStyle(.secondary)
            }
            Picker("Önizleme", selection: Binding(get: { model.mode }, set: model.selectMode)) {
                ForEach(Model.Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden().fixedSize()
            if let current = model.current {
                plates(current, select: model.selectPlate)
                switch model.mode {
                case .model:
                    if current.geometry != nil {
                        Picker("Yön", selection: Binding(get: { model.lower }, set: model.showLower)) {
                            Text("Üst").tag(false)
                            Text("Alt").tag(true)
                        }.pickerStyle(.segmented).fixedSize()
                    }
                    preview(current, scene: model.displayedScene, height: 285)
                    metrics(current)
                case .layers:
                    if model.canShowLayers {
                        ToolpathPreviewView(viewModel: model.layers, height: 285)
                    } else {
                        Text(current.file.issue ?? "Bu plakada katman verisi yok.")
                    }
                    metrics(current)
                case .comparison:
                    comparison(current)
                }
            } else {
                ProgressView("Sürüm okunuyor…").frame(maxWidth: .infinity, minHeight: 250)
            }
            Divider()
            ViewThatFits(in: .horizontal) {
                HStack { actions }
                VStack(alignment: .leading) { actions }
            }
            let attempts = model.attempts
            if !attempts.isEmpty {
                Divider()
                HStack {
                    Text("Baskı geçmişi").font(.headline).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Yenile", action: model.refreshHistory)
                        .accessibilityLabel("Baskı geçmişini yenile")
                }
                ForEach(attempts) { attempt in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(attempt.title).fontWeight(.medium)
                        if let summary = attempt.summary { Text(summary).foregroundStyle(.secondary) }
                        if let lesson = attempt.lesson {
                            if !attempt.filament.isEmpty { Text(attempt.filament) }
                            if let calibration = attempt.calibration { Text(calibration) }
                            findings("Doğrulananlar", lesson.confirmed)
                            findings("Gözlemler", lesson.observations)
                            findings("Denenecekler", lesson.experiments)
                            findings("Bilinmeyenler", lesson.unknown)
                        }
                    }
                    .textSelection(.enabled)
                    .accessibilityElement(children: .contain)
                }
            }
            DisclosureGroup("Arşiv kaydı") {
                VersionRowView(viewModel: row)
                Text(row.version.label).textSelection(.enabled)
                if let note = row.note { Text(note).textSelection(.enabled) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task { await model.load() }
        .task(id: model.historyKey) { await model.loadHistory() }
        .task(id: model.comparisonKey) { await model.loadReference() }
        .task(id: model.lower) { await model.loadUnderside() }
        .onChange(of: siblings.map(\.version)) { _, versions in model.update(versions) }
    }

    @ViewBuilder private func findings(_ title: String, _ values: [String]) -> some View {
        if !values.isEmpty {
            Text(title).font(.callout.bold()).accessibilityAddTraits(.isHeader)
            Text(values.joined(separator: "\n"))
        }
    }

    @ViewBuilder private var actions: some View {
        Button("Yazdır") { Task { await row.print() } }.buttonStyle(.borderedProminent)
            .disabled(!row.canPrint).help(row.printHelp)
        Button("Filamenti değiştir") { Task { await preparation.changeFilament(for: row.version) } }
            .disabled(preparation.working)
        Button("Bambu Studio’da aç") { Task { await row.openInStudio() } }
    }

    @ViewBuilder private func plates(_ details: Model.Details, select: @escaping (Int) -> Void) -> some View {
        if details.file.plates.count > 1, let number = details.number {
            Picker("Plaka", selection: Binding(get: { number }, set: select)) {
                ForEach(details.file.plates, id: \.self) { Text("Plaka \($0)").tag($0) }
            }.fixedSize()
        }
    }

    @ViewBuilder private func preview(_ details: Model.Details, scene: ModelPlateScene?, height: CGFloat) -> some View {
        if let scene {
            ModelMetalView(scene: scene).frame(height: height).clipShape(RoundedRectangle(cornerRadius: 10))
                .accessibilityLabel("3B model, \(details.version.label)")
            if let dimensions = scene.dimensionText {
                Text(dimensions).bold().monospacedDigit().textSelection(.enabled)
            }
            if let geometry = details.geometry {
                Text(geometry.mesh).font(.caption).foregroundStyle(.secondary)
            }
        } else if details.geometry != nil {
            ProgressView()
        } else {
            Text(details.file.issue ?? "Bu plakada 3B model yok.")
        }
    }

    private func metrics(_ details: Model.Details) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(details.materials) { material in
                HStack {
                    if let hex = material.hex, let color = Color(filamentHex: hex) {
                        Circle().fill(color).frame(width: 11, height: 11).overlay(Circle().stroke(.secondary))
                    }
                    Text(material.name)
                }
            }
            Text("Tüketim \(details.weight) · Tahmini süre \(details.time)").fontWeight(.medium)
            if !details.settings.isEmpty { Text(details.settings).font(.caption).foregroundStyle(.secondary) }
        }
    }

    @ViewBuilder private func comparison(_ current: Model.Details) -> some View {
        if let id = model.referenceID {
            Picker("Karşılaştır", selection: Binding(get: { id }, set: { model.selectReference($0) })) {
                ForEach(model.choices) { Text($0.label).tag($0.id) }
            }
            if let other = model.reference {
                plates(other, select: model.selectReferencePlate)
                HStack(alignment: .top) {
                    column(other).id(other.version.id)
                    Divider()
                    column(current)
                }
                Text("Seçili sürümdeki değişiklikler").font(.headline)
                Text(current.changes(from: other).joined(separator: " · "))
                if current.settings != other.settings { Text("Baskı ayarları farklı") }
                if current.materials.map(\.name) != other.materials.map(\.name) { Text("Filament bilgileri farklı") }
            } else { ProgressView() }
        } else {
            Text("Bu projede karşılaştırılacak başka sürüm yok.")
        }
    }

    private func column(_ details: Model.Details) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(details.version.label).font(.headline)
            preview(details, scene: details.geometry?.scene, height: 180)
            metrics(details)
            if !details.version.note.isEmpty { Text(details.version.note) }
        }.frame(maxWidth: .infinity)
    }
}
