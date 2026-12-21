import SwiftUI

/// Filament kontrolünün sorduğu baskının adı, sürümü, tablası, zamanı ve sonucu.
struct CheckedPrintRows: View {
    let print: CheckedPrint

    var body: some View {
        LabeledContent("Model", value: print.title)
        if let version = print.version { LabeledContent("Sürüm", value: version) }
        LabeledContent("Tabla", value: print.plate)
        LabeledContent("Başladı", value: print.started)
        if let ended = print.ended { LabeledContent("Bitti", value: ended) }
        LabeledContent("Sonuç", value: print.outcome)
    }
}
