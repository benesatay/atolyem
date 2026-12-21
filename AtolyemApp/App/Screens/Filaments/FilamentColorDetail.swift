import SwiftUI

struct FilamentColorDetail: View {
    @ObservedObject var model: FilamentsViewModel
    var body: some View {
        if let product = model.selectedProduct, let color = model.selectedColor {
            VStack(alignment: .leading, spacing: 18) {
                Text(product.title).font(.callout).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    FilamentSwatch(hex: color.hex, style: color.style)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(color.name).font(.title2.weight(.medium))
                        Text("\(color.spools.count) ayrı makara").foregroundStyle(.secondary)
                    }
                }
                CardList(data: model.selectedRows) { row in FilamentRowView(viewModel: row) }
                Button { model.addSelectedColor() } label: { Label("Bu renkten makara ekle", systemImage: "plus") }
                Divider()
                Text("Baskı profili").font(.caption).foregroundStyle(.secondary)
                Text(model.profileSummary).font(.callout)
            }.frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}
