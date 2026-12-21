import SwiftUI

struct VersionThumbnail: View {
    let source: AppImage.Source?
    let size: CGFloat

    var body: some View {
        AppImage(source: source, placeholder: .system("cube"))
            .padding(4)
            .frame(width: size, height: size)
            .background {
                // Studio'nun saydam önizlemelerindeki koyu modeller karanlık temada da görünür kalmalı.
                if case .image = source { Color.white.opacity(0.9) }
                else { Color.primary.opacity(0.04) }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}
