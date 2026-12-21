import SwiftUI

struct CameraCardView: View {
    @ObservedObject var viewModel: CameraCardViewModel

    var body: some View {
        if viewModel.isAvailable {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionTitle("Kamera")
                    Spacer()
                    if viewModel.isRecording {
                        Label("Baskı kareleri kaydediliyor", systemImage: "record.circle").font(.callout).foregroundStyle(.secondary)
                    }
                }
                Card(padding: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        ZStack {
                            Color.black
                            if let frame = viewModel.frame {
                                AppImage(source: .image(frame))
                            } else if viewModel.isWaiting {
                                ProgressView().controlSize(.small)
                            }
                        }
                        .aspectRatio(viewModel.aspectRatio, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: CornerRadius.tile, style: .continuous))
                        .accessibilityElement()
                        .accessibilityLabel("Yazıcı kamerası")
                        if let status = viewModel.status {
                            Text(status).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .onAppear { viewModel.appear() }
            .onDisappear { viewModel.disappear() }
        }
    }
}
