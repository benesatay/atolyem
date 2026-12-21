import SwiftUI

/// İlk açılış: arşiv seçilmeden pencere yalnız bunu gösterir. Boş klasör seçilirse yeni arşiv kurulur.
struct ArchiveSetupView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(spacing: 16) {
            BrandMark(size: 64)
            Text("Atölyem'e hoş geldin").font(.largeTitle.weight(.bold)).accessibilityAddTraits(.isHeader)
            Text("Projelerin, sürümlerin ve kayıtların tek bir klasörde tutulur. Mevcut arşivini ya da yeni arşiv için boş bir klasör seç.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 420)
            Button("Arşiv klasörü seç…") {
                guard let url = FilePanels.chooseArchiveFolder(startingAt: nil) else { return }
                Task { await viewModel.useArchive(at: url) }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
