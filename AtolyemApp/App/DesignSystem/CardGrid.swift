import SwiftUI

/// Pencere genişledikçe sütun sayısı artan kart ızgarası.
struct CardGrid<Data: RandomAccessCollection, Item: View>: View where Data.Element: Identifiable {
    let data: Data
    var minimumWidth: CGFloat = 170
    @ViewBuilder let item: (Data.Element) -> Item

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minimumWidth), spacing: 16, alignment: .top)], spacing: 16) {
            ForEach(data) { item($0) }
        }
    }
}
