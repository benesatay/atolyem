import SwiftUI

struct PrinterCardView: View {
    @ObservedObject var viewModel: PrinterCardViewModel

    var body: some View {
        Card(padding: 20) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Label("Bambu Lab A1", systemImage: "printer.fill").font(.headline).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if viewModel.isConnected {
                        light
                        StatusBadge(label: viewModel.status)
                    } else {
                        Text(viewModel.connection).font(.callout).foregroundStyle(.secondary)
                    }
                }
                if let name = viewModel.spoolName {
                    spool(name)
                }
                if viewModel.needsConnection {
                    HStack {
                        Text("Durumu görmek için yazıcıya bağlan.").foregroundStyle(.secondary)
                        Spacer()
                        Button("Bağlan") { viewModel.connect() }.buttonStyle(.borderedProminent)
                    }
                } else if viewModel.isPrinting {
                    progress
                } else {
                    temperatures
                }
            }
        }
    }

    @ViewBuilder private var light: some View {
        if let on = viewModel.lightOn {
            if viewModel.changingLight {
                ProgressView().controlSize(.small).accessibilityLabel("Işık durumu bekleniyor")
            }
            Toggle(isOn: Binding(get: { on }, set: { value in
                Task { await viewModel.setLight(on: value) }
            })) {
                Label("Işık", systemImage: on ? "lightbulb.fill" : "lightbulb")
            }
            .toggleStyle(.switch)
            .disabled(viewModel.changingLight)
        } else {
            Text("Işık durumu bilinmiyor").font(.callout).foregroundStyle(.secondary)
        }
    }

    private func spool(_ name: String) -> some View {
        HStack(spacing: 6) {
            if let color = viewModel.spoolHex.flatMap({ Color(filamentHex: $0) }) {
                Circle().fill(color).overlay(Circle().strokeBorder(.secondary.opacity(0.4))).frame(width: 12, height: 12)
                    .accessibilityHidden(true)
            }
            Text("Filament").foregroundStyle(.secondary)
            Text(name)
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(viewModel.jobName)
                .font(.title2.weight(.semibold))
                .lineLimit(1)
            ProgressView(value: viewModel.progress, total: 100)
                .accessibilityLabel("İlerleme")
            HStack(alignment: .firstTextBaseline) {
                Text(viewModel.percentText)
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                if let remaining = viewModel.remainingText {
                    Text(remaining).foregroundStyle(.secondary)
                }
                if let layers = viewModel.layerText {
                    Text(layers).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                temperatures
            }
            .monospacedDigit()
            controls
        }
    }

    private var temperatures: some View {
        HStack(spacing: 14) {
            reading("Nozül", viewModel.nozzle)
            reading("Tabla", viewModel.bed)
        }
    }

    private func reading(_ label: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Text(label).foregroundStyle(.secondary)
            Text(value).monospacedDigit()
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
    }

    private var controls: some View {
        HStack {
            if viewModel.isPaused {
                Button { Task { await viewModel.resume() } } label: { Label("Devam et", systemImage: "play.fill") }
                    .buttonStyle(.borderedProminent)
                    .disabled(!viewModel.canResume)
            } else {
                Button { Task { await viewModel.pause() } } label: { Label("Duraklat", systemImage: "pause.fill") }
                    .disabled(!viewModel.canPause)
            }
            Button(role: .destructive) { viewModel.requestStop() } label: { Label("Durdur", systemImage: "stop.fill") }
                .disabled(!viewModel.canStop)
            if viewModel.isSending { ProgressView().controlSize(.small).accessibilityLabel("Komut gönderiliyor") }
        }
        .controlSize(.large)
        .confirmationDialog("Baskı durdurulsun mu?", isPresented: Binding(get: { viewModel.confirmingStop }, set: { if !$0 { viewModel.cancelStop() } })) {
            Button("Durdur", role: .destructive) { Task { await viewModel.confirmStop() } }
            Button("Vazgeç", role: .cancel) { viewModel.cancelStop() }
        } message: {
            Text("Durdurulan baskı devam ettirilemez.")
        }
    }
}
