import SwiftUI

struct FilamentsView: View {
    @ObservedObject var viewModel: FilamentsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Elindeki makaralar.").foregroundStyle(.secondary)
                Spacer()
                Button { Task { await viewModel.importFromStudio() } } label: { Label("Studio'dan aktar", systemImage: "square.and.arrow.down") }
                    .disabled(!viewModel.canImportFromStudio)
                    .help(viewModel.importHelp)
                Button { viewModel.add() } label: { Label("Makara ekle", systemImage: "plus") }
            }
            ForEach(viewModel.pendingChecks) { job in
                Button("Baskı sonrası filament kontrolü · \(job.started)") { viewModel.check(job) }
            }
            if viewModel.rows.isEmpty {
                ContentUnavailableView("Henüz filament yok", systemImage: "paintpalette", description: Text("Elindeki makaraları ekle ya da Studio profillerini aktar."))
            } else {
                HStack(alignment: .top, spacing: 24) {
                    FilamentProductList(model: viewModel).frame(width: 260)
                    FilamentColorDetail(model: viewModel)
                }
            }
        }
        .task { await viewModel.load() }
        .confirmationDialog("Sıcaklık aralığı değişsin mi?", isPresented: Binding(get: { viewModel.proposal != nil }, set: { if !$0 { viewModel.cancelProposal() } }),
                            presenting: viewModel.proposal) { proposal in
            Button("Değiştir") { Task { await viewModel.confirmProposal(proposal) } }
            Button("Vazgeç", role: .cancel) { viewModel.cancelProposal() }
        } message: { proposal in
            Text("Ajan istedi. Gönderimde dosyanın sıcaklıkları bu aralığa göre denetlenir.\n" + proposal.text)
        }
        .confirmationDialog("Filament silinsin mi?", isPresented: Binding(get: { viewModel.deletingFilament != nil }, set: { if !$0 { viewModel.cancelDelete() } }),
                            presenting: viewModel.deletingFilament) { filament in
            Button("Sil", role: .destructive) { Task { await viewModel.confirmDelete(filament) } }
            Button("Vazgeç", role: .cancel) { viewModel.cancelDelete() }
        } message: { _ in
            if let text = viewModel.deletingText { Text(text) }
        }
    }
}
