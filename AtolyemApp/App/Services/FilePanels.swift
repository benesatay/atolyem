import AppKit

@MainActor
enum FilePanels {
    static func chooseArchiveFolder(startingAt root: String?) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = root.map { URL(fileURLWithPath: $0) }
        panel.message = "Mevcut bir arşivi ya da boş bir klasörü seç"
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func choosePrintFile(sliced: Bool = false) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = sliced ? "Dilimlenmiş .gcode.3mf dosyasını seç" : "Studio proje dosyasını (.3mf) seç"
        return panel.runModal() == .OK ? panel.url?.path : nil
    }
}
