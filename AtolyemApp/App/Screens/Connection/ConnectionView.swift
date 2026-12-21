import SwiftUI

struct ConnectionView: View {
    @ObservedObject var viewModel: ConnectionViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Card(padding: 20) {
                HStack(spacing: 14) {
                    Image(systemName: "printer.fill").font(.title2).foregroundStyle(.green).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Bambu Lab A1").font(.headline)
                        Text(viewModel.connection).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if viewModel.isConnectedOrConnecting {
                        Button("Bağlantıyı kes") { viewModel.disconnect() }
                    } else {
                        Button("Bağlan") { viewModel.connect() }
                            .buttonStyle(.borderedProminent)
                            .disabled(!viewModel.canConnect)
                            .help(viewModel.isPaired ? "" : "Önce sertifikayı eşle")
                    }
                }
                .controlSize(.large)
            }
            if let error = viewModel.monitorError {
                HStack {
                    Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    if viewModel.monitorErrorSettings != nil {
                        Spacer()
                        Button("Yerel Ağ ayarını aç") { viewModel.openMonitorErrorSettings() }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Yazıcı bilgileri")
                Card {
                    Form {
                        TextField("Yerel IP", text: $viewModel.ip, prompt: Text("Yazıcının ağ ayarlarındaki IP"))
                        TextField("Seri numarası", text: $viewModel.serial)
                        SecureField("Erişim kodu", text: $viewModel.code, prompt: Text(viewModel.hasStoredCode ? "Kayıtlı; değiştirmek için yeni kodu gir" : "Yazıcının ekranındaki kod"))
                    }
                }
                Text("Erişim kodu yalnız Anahtar Zinciri’nde saklanır.").font(.caption).foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Güvenlik")
                Card {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Sertifika eşlemesi")
                            Text(viewModel.isPaired ? "Eşlendi" : "Bağlanmadan önce bir kez eşle")
                                .font(.callout)
                                .foregroundStyle(viewModel.isPaired ? .green : .orange)
                                .help(viewModel.storedPin)
                        }
                        Spacer()
                        Button(viewModel.isPaired ? "Yeniden eşle" : "Eşle") { Task { await viewModel.inspect() } }
                            .disabled(!viewModel.canInspect)
                    }
                }
                if viewModel.hasStoredCode {
                    Button("Kayıtlı erişim kodunu sil", role: .destructive) { viewModel.forgetStoredCode() }
                        .buttonStyle(.link)
                        .font(.callout)
                }
            }
        }
        .confirmationDialog("Bu yazıcıyla eşlensin mi?", isPresented: Binding(get: { viewModel.showPairing }, set: { if !$0 { viewModel.cancelPairing() } }), titleVisibility: .visible) {
            Button("Eşle") { viewModel.acceptPin() }
            Button("Vazgeç", role: .cancel) { viewModel.cancelPairing() }
        } message: {
            Text("Sertifika Bambu Lab imzalı ve seri numarası uyuşuyor.\nSHA-256: \(viewModel.inspectedPin)")
        }
    }
}
