import XCTest
@testable import Atolyem

@MainActor final class AgentAccessTests: XCTestCase {
    private func request(_ name: String, _ arguments: [String: Any] = [:]) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["name": name, "arguments": arguments] as [String: Any])
    }

    func testOnlyListedOperationsCanReachConsent() async throws {
        let access = AgentAccess()
        for data in try [request("screenshot"), request("clipboard"), request("shell"), request("open_screen", ["screen": "settings"]),
                         request("open_screen", ["screen": "versions", "app": "other"]), request("status", ["window": 2]),
                         request("search_projects", ["query": "a", "capture": true]), request("list_versions", ["project": 1]),
                         request("print_history", ["path": "sample"]), request("print_history", ["job": 1]),
                         request("cleanup", ["approved": true]), request("request_print"),
                         request("request_print", ["version": "sample", "confirm": true]),
                         request("close_print_dialog"), request("close_print_dialog", ["version": 1]),
                         request("close_print_dialog", ["version": "sample", "confirm": true]),
                         request("start_print"), request("pause_print"), request("stop_print")] {
            let allowed = await access.allow(data, active: { true }) { _, _, _ in XCTFail(); return true }
            XCTAssertFalse(allowed)
        }
    }

    func testViewingAndOpeningPrintDialogNeedOnlyEnabledAccess() async throws {
        let access = AgentAccess()
        for data in try [request("status"), request("list_projects"), request("list_versions"),
                         request("print_history", ["project": "test", "version": "v", "job": "j", "offset": 0, "limit": 1]),
                         request("list_filaments"), request("search_projects", ["query": "sample"]),
                         request("open_screen", ["screen": "versions"]), request("open_screen", ["screen": "filaments"]),
                         request("preview_plates", ["version": "sample"]),
                         request("preview_toolpath", ["version": "sample", "plate": 1]),
                         request("request_print", ["version": "sample"]),
                         request("close_print_dialog", ["version": "sample"])] {
            for enabled in [true, false] {
                let allowed = await access.allow(data, active: { enabled }) { _, _, _ in XCTFail(); return false }
                XCTAssertEqual(allowed, enabled)
            }
        }
    }

    func testProjectPreparationThroughPrintDialogNeedsNoPrompts() async throws {
        let access = AgentAccess()
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let work = root.appendingPathComponent("projects/sample/work")
        try files.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: root) }
        let model = work.appendingPathComponent("model.3mf")
        try Data().write(to: model)
        for data in try [request("prepare_inspect", ["file": model.path]),
                         request("add_filament", ["brand": "sample", "material": "PETG", "color": "black"]),
                         request("prepare_run", ["project": "sample", "assignments": [["slot": 1, "filament": "sample"]]]),
                         request("request_print", ["version": "sample"])] {
            for enabled in [true, false] {
                let allowed = await access.allow(data, archiveRoot: root.path, active: { enabled }) { _, _, _ in
                    XCTFail("Beklenmeyen onay")
                    return false
                }
                XCTAssertEqual(allowed, enabled)
            }
        }
        let outside = root.appendingPathComponent("projects-other/model.3mf")
        try files.createDirectory(at: outside.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: outside)
        let alias = work.appendingPathComponent("alias.3mf")
        try files.createSymbolicLink(at: alias, withDestinationURL: outside)
        for arguments in [["file": outside.path], ["file": alias.path], ["file": model.path, "link": "external"],
                          ["file": root.path + "/projects/../projects-other/model.3mf"], ["file": work.path + "/other.txt"]] {
            let data = try request("prepare_inspect", arguments)
            let allowed = await access.allow(data, archiveRoot: root.path, active: { true }) { _, _, _ in false }
            XCTAssertFalse(allowed)
        }
    }

    func testProjectImportOnlySkipsPromptsForLocalPair() async throws {
        let access = AgentAccess()
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let work = root.appendingPathComponent("projects/design/work")
        try files.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: root) }
        let model = work.appendingPathComponent("valve.3mf")
        let slice = work.appendingPathComponent("valve.gcode.3mf")
        let other = work.appendingPathComponent("other.gcode.3mf")
        let outside = root.appendingPathComponent("valve.gcode.3mf")
        for url in [model, slice, other, outside] { try Data().write(to: url) }
        let pair: [String: Any] = ["project": "archive", "sameJob": true, "modelPath": model.path, "slicedPath": slice.path]
        for enabled in [true, false] {
            let allowed = await access.allow(try request("import_version", pair), archiveRoot: root.path, active: { enabled }) {
                _, _, _ in XCTFail("Beklenmeyen onay"); return false
            }
            XCTAssertEqual(allowed, enabled)
        }
        func checkPrompts(_ changes: [String: Any]) async throws {
            var steps: [Bool] = []
            let data = try request("import_version", pair.merging(changes) { _, new in new })
            let allowed = await access.allow(data, archiveRoot: root.path, active: { true }) { _, _, sensitive in
                steps.append(sensitive)
                return !sensitive
            }
            XCTAssertFalse(allowed)
            XCTAssertEqual(steps, [false, true])
        }
        try await checkPrompts(["sameJob": false])
        try await checkPrompts(["source": "external"])
        try await checkPrompts(["slicedPath": other.path])
        try await checkPrompts(["slicedPath": outside.path])
        try await checkPrompts(["newProjectTitle": "new"])
        try files.removeItem(at: slice)
        try await checkPrompts([:])
        try files.createSymbolicLink(at: slice, withDestinationURL: outside)
        try await checkPrompts([:])
    }

    func testExternalFilesAndSensitiveChangesRequireBothConfirmations() async throws {
        let access = AgentAccess()
        for data in try [request("cleanup", ["projects": ["sample"]]), request("prepare_inspect", ["file": "sample"]),
                         request("import_version", ["modelPath": "model", "slicedPath": "slice", "sameJob": true]),
                         request("update_filament", ["filament": "sample"])] {
            for accept in [true, false] {
                var steps: [Bool] = []
                let allowed = await access.allow(data, active: { true }) { _, _, sensitive in
                    steps.append(sensitive)
                    return !sensitive || accept
                }
                XCTAssertEqual(steps, [false, true])
                XCTAssertEqual(allowed, accept)
            }
        }
    }

    func testSeparateConsentExpiryAndRevocation() async throws {
        let access = AgentAccess()
        let data = try request("cleanup", ["projects": ["sample"]])
        var steps: [Bool] = []
        let denied = await access.allow(data, active: { true }) { _, _, sensitive in
            steps.append(sensitive)
            return !sensitive
        }
        XCTAssertEqual(steps, [false, true])
        XCTAssertFalse(denied)
        let granted = await access.allow(data, active: { true }) { _, _, _ in true }
        XCTAssertTrue(granted)
        var active = true
        let revoked = await access.allow(data, active: { active }) { _, _, sensitive in
            active = !sensitive
            return true
        }
        XCTAssertFalse(revoked)
        var time = ContinuousClock.now
        let expired = await access.allow(data, active: { true }, now: { time }) { _, _, _ in
            time = time.advanced(by: .seconds(60))
            return true
        }
        XCTAssertFalse(expired)
    }
}
