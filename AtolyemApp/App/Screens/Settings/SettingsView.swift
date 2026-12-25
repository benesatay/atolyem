import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Arşiv")
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "folder").foregroundStyle(.secondary).accessibilityHidden(true)
                            Text(viewModel.root ?? "").lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                            Spacer()
                            Button("Değiştir…") {
                                guard let url = FilePanels.chooseArchiveFolder(startingAt: viewModel.root) else { return }
                                Task { await viewModel.useArchive(at: url) }
                            }
                        }
                        Divider()
                        Toggle("Yalnız son basılan sürümü sakla", isOn: Binding(get: { viewModel.keepsOnlyLatestPrint },
                                                                                set: { viewModel.setKeepsOnlyLatestPrint($0) }))
                        Text("Her parçanın en son biten baskısının sürümü Git'e gider. Ondan önceki sürümler, yeni sürüm Git'e gönderildikten sonra silinir ve 30 gün Sürümler'den geri alınabilir. Saklanan ve nihai sürümler kalır; basılmamış yeni sürümler yalnız Mac'te durur.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Baskı kamerası")
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("Otomatik aydınlatma", isOn: Binding(get: { viewModel.automaticLighting }, set: { viewModel.setAutomaticLighting($0) }))
                        Text("Baskı sırasında 19.00–07.00 arasında veya görüntü karardığında ışık yanar. Baskı bitince yalnızca otomatik açılan ışık söner. Işığı elle değiştirirsen o baskı boyunca seçim korunur.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Bildirimler")
                Card {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Baskı bitince haber ver")
                            Text(viewModel.notificationStatus).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let action = viewModel.notificationAction {
                            Button(action) { Task { await viewModel.requestNotifications() } }
                        } else {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
                        }
                    }
                    .task { await viewModel.loadNotifications() }
                    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                        Task { await viewModel.loadNotifications() }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Ajan erişimi")
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("Yapay zekâ ajanları Atölyem'i kullanabilsin", isOn: Binding(get: { viewModel.agentAccess }, set: { viewModel.setAgentAccess($0) }))
                        Text("Ajan hazırlık yapabilir ve sürüm ekleyebilir. Baskıyı yalnız sen başlatırsın: ajan Yazdır sayfasını açar, teyit ve gönderim sende kalır.")
                            .font(.caption).foregroundStyle(.secondary)
                        if viewModel.agentAccess {
                            Text("Claude Code").font(.caption)
                            Text(viewModel.agentCommand).font(.caption.monospaced()).textSelection(.enabled)
                            Text("Codex · ~/.codex/config.toml").font(.caption)
                            Text(viewModel.codexConfig).font(.caption.monospaced()).textSelection(.enabled)
                        }
                    }
                }
            }
            Text(viewModel.versionText).font(.caption).foregroundStyle(.tertiary)
        }
    }
}
