import SwiftUI
import AppKit

/// Artwork is bundled locally; displaying the brand makes no network request.
enum BrandAssets {
    static var mark:NSImage? {
        guard let url=Bundle.main.url(forResource:"BrandMark",withExtension:"png") else{return nil}
        return NSImage(contentsOf:url)
    }
    static func applyApplicationIcon() {
        if let image=mark {NSApplication.shared.applicationIconImage=image}
    }
}
struct BrandMark:View {
    var size:CGFloat=48
    var body:some View {
        Group {
            if let image=BrandAssets.mark {Image(nsImage:image).resizable().interpolation(.high).scaledToFit()}
            else {Image(systemName:"cube.transparent.fill").resizable().scaledToFit().foregroundStyle(.green)}
        }.frame(width:size,height:size).accessibilityHidden(true)
    }
}
