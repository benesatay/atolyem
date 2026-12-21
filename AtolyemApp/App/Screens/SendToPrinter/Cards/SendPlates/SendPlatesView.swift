import SwiftUI

/// Yazdır sayfasının plaka kartları ve isteğe bağlı katman önizlemesi.
struct SendPlatesView: View {
    @ObservedObject var viewModel: SendPlatesViewModel
    let selected: Int
    let onSelect: ((Int) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PlateGalleryView(viewModel: viewModel.gallery, selected: selected, imageSize: 110, onSelect: onSelect)
            if viewModel.showsToolpath {
                Button("Katman önizlemesini kapat") { viewModel.hideToolpath() }
                ToolpathPreviewView(viewModel: viewModel.toolpath, height: 240, scrollsPage: true)
            } else {
                Button("Katman önizlemesini göster") { viewModel.showToolpath() }
                    .help("Seçili plakanın yollarını destek ve brimle birlikte gösterir")
            }
        }
    }
}
