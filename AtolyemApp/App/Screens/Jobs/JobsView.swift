import SwiftUI

struct JobsView: View {
    @ObservedObject var viewModel: JobsViewModel

    var body: some View {
        if !viewModel.pendingFilamentJobs.isEmpty {
            GroupBox("Filament kontrolü bekleyen baskılar") {
                VStack(alignment: .leading) {
                    ForEach(viewModel.pendingFilamentJobs) { job in
                        Button("\(viewModel.title(for: job)) · Filamentleri kontrol et") { viewModel.checkFilaments(job) }
                    }
                }
            }
        }
        if !viewModel.builds.isEmpty {
            SectionTitle("İşler")
            CardList(data: viewModel.builds) { row in BuildRowView(viewModel: row) }
            SectionTitle("Baskı denemeleri")
        }
        if viewModel.rows.isEmpty {
            ContentUnavailableView("Henüz baskı yok", systemImage: "printer", description: Text("Yazıcı bağlıyken başlayan baskılar burada listelenir."))
        } else {
            CardList(data: viewModel.rows) { row in JobRowView(viewModel: row) }
        }
    }
}
