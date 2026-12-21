import SwiftUI

/// Sistem simgesi, asset, uzak URL veya önceden çözülmüş küçük görsel; yükleme ve hatada `placeholder` gösterir.
struct AppImage: View {
    enum Source: Equatable {
        case system(String)
        case asset(String)
        case url(URL)
        case image(CGImage)
    }

    let source: Source?
    var placeholder: Source = .system("photo")

    var body: some View {
        switch source {
        case .url(let url):
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    local(placeholder)
                }
            }
        case .image(let image):
            Image(decorative: image, scale: 1).resizable().scaledToFit()
        case .some(let source):
            local(source)
        case nil:
            local(placeholder)
        }
    }

    @ViewBuilder private func local(_ source: Source) -> some View {
        switch source {
        case .system(let name): Image(systemName: name)
        case .asset(let name): Image(name).resizable().scaledToFill()
        case .url, .image: Image(systemName: "photo")
        }
    }
}
