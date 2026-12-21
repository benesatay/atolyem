import SwiftUI

struct FilamentProductList: View {
    @ObservedObject var model: FilamentsViewModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(model.products) { product in
                Card(padding: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Button { model.selectProduct(product.id) } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(product.title).font(.body.weight(.medium))
                                Text("\(product.colors.count) renk · \(product.spools.count) makara").font(.caption).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
                        }.buttonStyle(.plain)
                        if model.selectedProductID == product.id {
                            ForEach(product.colors) { color in
                                Divider()
                                Button { model.selectColor(color.id) } label: {
                                    HStack {
                                        FilamentSwatch(hex: color.hex, style: color.style)
                                        Text(color.name)
                                        Spacer()
                                        Text("\(color.spools.count)").foregroundStyle(.secondary)
                                    }.padding(.horizontal, 16).padding(.vertical, 11)
                                        .background(model.selectedColorID == color.id ? Color.selectedRow : Color.clear)
                                }.buttonStyle(.plain).accessibilityLabel("\(color.name), \(color.spools.count) makara")
                                    .accessibilityAddTraits(model.selectedColorID == color.id ? .isSelected : [])
                            }
                        }
                    }
                }
            }
        }
    }
}
