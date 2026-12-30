import AppKit
import OSLog

@MainActor final class AgentAccess {
    private let log = Logger(subsystem: "local.atolyem", category: "agent")
    private var pending = false

    func allow(_ data: Data, archiveRoot: String? = nil, active: () -> Bool, now: () -> ContinuousClock.Instant = { .now },
               completeLimits: ([String: Any]) async -> Bool? = { _ in nil },
               confirm: (String, String, Bool) async -> Bool) async -> Bool {
        var action = "unknown"
        var granted = false
        defer { log.notice("action=\(action, privacy: .public) allowed=\(granted)") }
        guard active(), !pending,
              let request = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              request.count == 2, let name = request["name"] as? String,
              let arguments = request["arguments"] as? [String: Any],
              let tool = AgentTools.definitions.first(where: { $0["name"] as? String == name }),
              let schema = tool["inputSchema"] as? [String: Any],
              let fields = schema["properties"] as? [String: Any] else { return false }
        action = name
        guard Set(arguments.keys).isSubset(of: fields.keys),
              (schema["required"] as? [String] ?? []).allSatisfy({ arguments[$0] != nil }),
              arguments.allSatisfy({ key, value in
                  guard let field = fields[key] as? [String: Any] else { return false }
                  if let options = field["enum"] as? [String] { return options.contains(value as? String ?? "") }
                  switch field["type"] as? String {
                  case "string": return value is String
                  case "array": return value is [Any]
                  case "object": return value is [String: Any]
                  case "integer": return value is Int
                  case "boolean": return value is Bool
                  case "number": return value is NSNumber
                  default: return false
                  }
              }),
              let details = try? JSONSerialization.data(withJSONObject: arguments, options: [.sortedKeys]),
              details.count <= 16384 else { return false }

        let direct = [AgentTools.status, AgentTools.printHistory, AgentTools.listProjects, AgentTools.listVersions, AgentTools.listFilaments,
                      AgentTools.searchProjects, AgentTools.openScreen, AgentTools.previewPlates,
                      AgentTools.previewToolpath, AgentTools.requestPrint, AgentTools.closePrintDialog, AgentTools.addFilament, AgentTools.prepareRun]
        if direct.contains(name) || (name == AgentTools.prepareInspect && isProjectModel(arguments, root: archiveRoot))
            || (name == AgentTools.importVersion && isProjectPair(arguments, root: archiveRoot)) {
            granted = true
            return true
        }

        pending = true
        defer { pending = false }
        let deadline = now().advanced(by: .seconds(60))
        if name == AgentTools.updateFilament, Set(arguments.keys) == ["filament", "product"],
           let values = arguments["product"] as? [String: Any], !values.isEmpty,
           Set(values.keys).isSubset(of: ["nozzle", "bed"]),
           let completed = await completeLimits(arguments) {
            granted = completed
            return false
        }
        let text = String(decoding: details, as: UTF8.self)
        guard await confirm(name, text, false), active(), now() < deadline else { return false }
        guard await confirm(name, text, true), active(), now() < deadline else { return false }
        granted = true
        return true
    }

    private func isProjectPair(_ arguments: [String: Any], root: String?) -> Bool {
        guard let root, let project = arguments["project"] as? String, !project.isEmpty,
              arguments["newProjectTitle"] == nil, (arguments["source"] as? String ?? "").isEmpty,
              arguments["sameJob"] as? Bool == true,
              let model = arguments["modelPath"] as? String, let slice = arguments["slicedPath"] as? String,
              !model.lowercased().hasSuffix(".gcode.3mf"), slice.lowercased().hasSuffix(".gcode.3mf"),
              isProjectModel(["file": model], root: root), isProjectModel(["file": slice], root: root) else { return false }
        let projects = URL(fileURLWithPath: root).resolvingSymlinksInPath().appendingPathComponent("projects")
        let file = URL(fileURLWithPath: model).resolvingSymlinksInPath()
        let output = URL(fileURLWithPath: slice).resolvingSymlinksInPath()
        let folder = file.deletingLastPathComponent()
        let parent = folder.deletingLastPathComponent().deletingLastPathComponent()
        return folder.lastPathComponent == "work" && parent.path == projects.path
            && !file.lastPathComponent.lowercased().hasSuffix(".gcode.3mf")
            && output.lastPathComponent.lowercased().hasSuffix(".gcode.3mf")
            && file.deletingPathExtension().path == output.deletingPathExtension().deletingPathExtension().path
    }

    private func isProjectModel(_ arguments: [String: Any], root: String?) -> Bool {
        guard let root, root.hasPrefix("/"), root != "/",
              let path = arguments["file"] as? String, !path.utf8.contains(0),
              (arguments["link"] as? String ?? "").isEmpty else { return false }
        let prefix = URL(fileURLWithPath: root, isDirectory: true).path + "/projects/"
        guard path.hasPrefix(prefix), !path.split(separator: "/").contains(".."),
              path.lowercased().hasSuffix(".3mf") else { return false }
        let resolved = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        let archive = URL(fileURLWithPath: root).resolvingSymlinksInPath()
        return resolved.path.hasPrefix(archive.path + "/projects/") &&
            resolved.pathExtension.lowercased() == "3mf" &&
            (try? resolved.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
    }

    static func prompt(_ name: String, _ details: String, _ sensitive: Bool, deadline: ContinuousClock.Instant) async -> Bool {
        guard let window = NSApp.mainWindow, window.isVisible, window.attachedSheet == nil else { return false }
        let alert = NSAlert()
        alert.messageText = sensitive ? "Hassas işlemi ayrıca onaylıyor musunuz?" : "Atölyem bu isteğe bir kez izin versin mi?"
        let description = AgentTools.definitions.first { $0["name"] as? String == name }?["description"] as? String ?? ""
        alert.informativeText = "Yerel köprü • İstemci adı doğrulanmadı • Toplam 60 saniye\n" + name + "\n" + description
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 420, height: 160))
        scroll.hasVerticalScroller = true
        let view = NSTextView(frame: scroll.contentView.bounds)
        view.isEditable = false
        view.isVerticallyResizable = true
        view.string = details
        scroll.documentView = view
        alert.accessoryView = scroll
        alert.addButton(withTitle: "Reddet")
        alert.addButton(withTitle: sensitive ? "İşlemi onayla" : "Bir kere izin ver")
        let timeout = Task { @MainActor in
            do { try await Task.sleep(until: deadline, clock: .continuous) } catch { return }
            if window.attachedSheet === alert.window { window.endSheet(alert.window, returnCode: .cancel) }
        }
        defer { timeout.cancel() }
        return await alert.beginSheetModal(for: window) == .alertSecondButtonReturn
    }
}
