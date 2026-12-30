import XCTest
@testable import Atolyem

@MainActor final class AgentSocketTests: XCTestCase {
    func testOpenBridgeRejectsInvalidReplacementAndRecoversOnSamePipe() throws {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: folder) }
        let app = folder.appendingPathComponent("Atolyem.app")
        let executable = app.appendingPathComponent("Contents/MacOS/Atolyem")
        try files.copyItem(at: Bundle.main.bundleURL, to: app)
        let bridge = Process()
        let input = Pipe(), output = Pipe()
        bridge.executableURL = executable
        bridge.arguments = [AgentBridge.argument]
        bridge.standardInput = input
        bridge.standardOutput = output
        bridge.environment = [:]
        guard fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) == 0 else {
            throw CocoaError(.fileWriteUnknown)
        }
        try bridge.run()
        defer {
            try? input.fileHandleForWriting.close()
            if bridge.isRunning { bridge.terminate() }
        }
        func send(_ ids: [Int]) throws {
            let lines = ids.map { "{\"jsonrpc\":\"2.0\",\"method\":\"ping\",\"id\":\($0)}\n" }.joined()
            try input.fileHandleForWriting.write(contentsOf: Data(lines.utf8))
        }
        var buffer = Data()
        func reply(_ id: Int?) throws -> [String: Any] {
            let reader = output.fileHandleForReading
            while !buffer.contains(10) {
                var fd = pollfd(fd: reader.fileDescriptor, events: Int16(POLLIN), revents: 0)
                guard poll(&fd, 1, 5000) > 0 else { throw CocoaError(.fileReadUnknown) }
                let chunk = reader.availableData
                guard !chunk.isEmpty else { throw CocoaError(.fileReadUnknown) }
                buffer.append(chunk)
            }
            let line = buffer.prefix { $0 != 10 }
            buffer.removeFirst(line.count + 1)
            let message = try XCTUnwrap(JSONSerialization.jsonObject(with: line) as? [String: Any])
            XCTAssertEqual(message["id"] as? Int, id)
            return message
        }

        try send([0])
        XCTAssertNotNil(try reply(0)["result"])
        try files.moveItem(at: app, to: folder.appendingPathComponent("initial.app"))
        try files.copyItem(at: Bundle.main.bundleURL, to: app)
        let handshake = """
        {"jsonrpc":"2.0","method":"initialize","id":1}
        {"jsonrpc":"2.0","method":"notifications/initialized"}

        """
        try input.fileHandleForWriting.write(contentsOf: Data(handshake.utf8))
        let first = try reply(1)
        XCTAssertNotNil(first["result"])
        try send([10])
        XCTAssertNotNil(try reply(10)["result"])
        try files.moveItem(at: app, to: folder.appendingPathComponent("previous.app"))
        try files.createDirectory(at: executable.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("invalid".utf8).write(to: executable)
        try send([2])
        let rejected = try reply(2)
        XCTAssertEqual((rejected["error"] as? [String: Any])?["code"] as? Int, -32603)
        try files.removeItem(at: executable)
        try files.copyItem(atPath: "/usr/bin/true", toPath: executable.path)
        try send([20])
        XCTAssertEqual((try reply(20)["error"] as? [String: Any])?["code"] as? Int, -32603)
        try files.removeItem(at: app)
        try files.copyItem(at: Bundle.main.bundleURL, to: app)
        let notification = try reply(nil)
        XCTAssertEqual(notification["method"] as? String, "notifications/tools/list_changed")
        let list = "{\"jsonrpc\":\"2.0\",\"method\":\"tools/list\",\"id\":30}\n"
        try input.fileHandleForWriting.write(contentsOf: Data(list.utf8))
        let result = try XCTUnwrap(try reply(30)["result"] as? [String: Any])
        let tools = try XCTUnwrap(result["tools"] as? [[String: Any]])
        XCTAssertTrue(tools.contains { $0["name"] as? String == "print_history" })
        try files.moveItem(at: app, to: folder.appendingPathComponent("second.app"))
        try files.copyItem(at: Bundle.main.bundleURL, to: app)
        try send([3, 4])
        XCTAssertEqual(try reply(nil)["method"] as? String, "notifications/tools/list_changed")
        XCTAssertNotNil(try reply(3)["result"])
        XCTAssertNotNil(try reply(4)["result"])
        XCTAssertTrue(bridge.isRunning)
    }

    /// `sockaddr_un` 104 baytla sınırlı; sistemin geçici klasörü bu sınırı aşabildiği için kısa bir yol kullanılır.
    private func socketPath() -> String {
        let directory = "/tmp/atolyem-" + UUID().uuidString.prefix(8)
        addTeardownBlock { try? FileManager.default.removeItem(atPath: directory) }
        return directory + "/agent.sock"
    }

    func testBridgeAnswersHandshakeAndToolListWithoutTheApp() throws {
        let initialize = try XCTUnwrap(AgentMCP.respond(to: ["jsonrpc": "2.0", "id": 1, "method": "initialize", "params": ["protocolVersion": "2025-03-26"]]) { _, _ in
            XCTFail("Tanışma uygulamaya gitmemeli"); return .failure("")
        })
        let result = try XCTUnwrap(initialize["result"] as? [String: Any])
        XCTAssertEqual(result["protocolVersion"] as? String, "2025-03-26")
        let capabilities = try XCTUnwrap(result["capabilities"] as? [String: Any])
        XCTAssertEqual((capabilities["tools"] as? [String: Bool])?["listChanged"], true)
        XCTAssertEqual((result["serverInfo"] as? [String: Any])?["name"] as? String, "atolyem")

        let list = try XCTUnwrap(AgentMCP.respond(to: ["jsonrpc": "2.0", "id": 2, "method": "tools/list"]) { _, _ in .failure("") })
        let tools = try XCTUnwrap((list["result"] as? [String: Any])?["tools"] as? [[String: Any]])
        XCTAssertEqual(tools.compactMap { $0["name"] as? String },
                       ["open_screen", "search_projects", "status", "print_history", "list_projects", "list_versions", "cleanup", "list_filaments", "add_filament", "update_filament", "prepare_inspect", "prepare_run", "import_version", "preview_plates", "preview_toolpath", "request_print", "close_print_dialog"])

        XCTAssertNil(AgentMCP.respond(to: ["jsonrpc": "2.0", "method": "notifications/initialized"]) { _, _ in .failure("") })
        let unknown = try XCTUnwrap(AgentMCP.respond(to: ["jsonrpc": "2.0", "id": 3, "method": "resources/list"]) { _, _ in .failure("") })
        XCTAssertEqual((unknown["error"] as? [String: Any])?["code"] as? Int, -32601)
    }

    func testToolCallCarriesTheReplyAndItsErrorFlag() throws {
        let response = try XCTUnwrap(AgentMCP.respond(to: ["jsonrpc": "2.0", "id": 4, "method": "tools/call", "params": ["name": "status", "arguments": ["a": 1]] as [String: Any]]) { name, arguments in
            XCTAssertEqual(name, "status"); XCTAssertEqual(arguments["a"] as? Int, 1)
            return .failure("Yazıcı bağlı değil.")
        })
        let result = try XCTUnwrap(response["result"] as? [String: Any])
        XCTAssertEqual(result["isError"] as? Bool, true)
        XCTAssertEqual((result["content"] as? [[String: Any]])?.first?["text"] as? String, "Yazıcı bağlı değil.")
    }

    func testImagesBecomeImageContentAfterTheText() throws {
        let response = try XCTUnwrap(AgentMCP.respond(to: ["jsonrpc": "2.0", "id": 5, "method": "tools/call", "params": ["name": "preview_plates"] as [String: Any]]) { _, _ in
            AgentReply(text: "[]", images: [.init(data: "aGVsbG8=", mimeType: "image/png")])
        })
        let content = try XCTUnwrap((response["result"] as? [String: Any])?["content"] as? [[String: Any]])
        XCTAssertEqual(content.count, 2)
        XCTAssertEqual(content[0]["type"] as? String, "text")
        XCTAssertEqual(content[1]["type"] as? String, "image")
        XCTAssertEqual(content[1]["data"] as? String, "aGVsbG8=")
        XCTAssertEqual(content[1]["mimeType"] as? String, "image/png")
    }

    func testClosedAppIsReportedAsAToolError() {
        let reply = AgentBridge.forward("status", [:], path: socketPath())
        XCTAssertTrue(reply.isError)
        XCTAssertEqual(reply.text, "Atölyem açık değil ya da Ayarlar'da Ajan erişimi kapalı.")
    }

    func testSocketIsPrivateAndRoundTripsOneMessage() async throws {
        let path = socketPath()
        let server = AgentSocketServer(path: path) { data in
            try! JSONEncoder().encode(AgentReply(text: String(decoding: data, as: UTF8.self)))
        }
        try server.start()
        defer { server.stop() }
        let attributes = try FileManager.default.attributesOfItem(atPath: path)
        XCTAssertEqual(attributes[.posixPermissions] as? Int, 0o600)
        let directory = try FileManager.default.attributesOfItem(atPath: (path as NSString).deletingLastPathComponent)
        XCTAssertEqual(directory[.posixPermissions] as? Int, 0o700)

        let reply = await Task.detached { AgentBridge.forward("list_projects", ["project": "test"], path: path) }.value
        XCTAssertFalse(reply.isError, reply.text)
        let echoed = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(reply.text.utf8)) as? [String: Any])
        XCTAssertEqual(echoed["name"] as? String, "list_projects")

        server.stop()
        XCTAssertFalse(FileManager.default.fileExists(atPath: path))
    }

    func testConnectionsBeyondTheLimitAreClosedUntilASlotFrees() async throws {
        let path = socketPath()
        let server = AgentSocketServer(path: path) { _ in Data("ok".utf8) }
        try server.start()
        defer { server.stop() }
        // Hiç istek yazmayan bağlantılar okuma zaman aşımına kadar yer tutar.
        let idle = try (0..<AgentSocketServer.connectionLimit).map { _ in
            let descriptor = try AgentSocket.open()
            XCTAssertEqual(try AgentSocket.withAddress(path) { connect(descriptor, $0, $1) }, 0)
            return descriptor
        }
        try await Task.sleep(for: .milliseconds(200))
        let rejected = await Task.detached { try? AgentSocket.call(Data("x".utf8), path: path) }.value
        XCTAssertTrue(rejected == nil || rejected == Data(), "sınırı aşan bağlantı yanıtsız kapanır")
        idle.forEach { close($0) }
        var reply: Data?
        for _ in 0..<20 where reply != Data("ok".utf8) {
            try await Task.sleep(for: .milliseconds(50))
            reply = await Task.detached { try? AgentSocket.call(Data("x".utf8), path: path) }.value
        }
        XCTAssertEqual(reply, Data("ok".utf8), "kapanan bağlantılar yer açar")
    }

    func testClientRequestsOverPrivateSocket() async throws {
        let path = socketPath()
        let test = TestApp()
        defer { test.tearDown() }
        let reads = expectation(description: "Her istemciden iki okuma")
        reads.expectedFulfillmentCount = 4
        reads.assertForOverFulfill = true
        let host = AgentHost(defaults: test.defaults, feedback: test.model.feedback, path: path,
                             prompt: { _, _, sensitive, _ in !sensitive }) { data in
            let request = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            XCTAssertTrue(["status", "print_history"].contains(request?["name"] as? String ?? ""))
            reads.fulfill()
            return try! JSONEncoder().encode(AgentReply(text: "ok"))
        }
        host.start()
        host.setEnabled(true)
        defer { host.stop() }
        for client in ["Claude", "Codex"] {
            let results = await Task.detached {
                let info = ["clientInfo": ["name": client]]
                _ = AgentMCP.respond(to: ["id": 1, "method": "initialize", "params": info]) { _, _ in .failure("") }
                return ["status", "print_history", "screenshot", "clipboard", "cleanup", "shell"].map { name in
                    let message: [String: Any] = ["id": 2, "method": "tools/call", "params": ["name": name]]
                    let result = AgentMCP.respond(to: message) { AgentBridge.forward($0, $1, path: path) }
                    return (result?["result"] as? [String: Any])?["isError"] as? Bool
                }
            }.value
            XCTAssertEqual(results, [false, false, true, true, true, true])
        }
        await fulfillment(of: [reads], timeout: 1)
    }

    func testRegularFileAtTheSocketPathIsNotRemoved() throws {
        let path = socketPath()
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try "veri".write(toFile: path, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try AgentSocketServer(path: path) { $0 }.start())
        XCTAssertEqual(try String(contentsOfFile: path, encoding: .utf8), "veri")
    }

    func testHostListensOnlyAfterStartAndWhileAccessIsOn() {
        let test = TestApp(); defer { test.tearDown() }
        let path = socketPath()
        let host = AgentHost(defaults: test.defaults, feedback: test.model.feedback, path: path) { $0 }
        defer { host.stop() }
        host.setEnabled(true)
        XCTAssertFalse(host.isListening)
        host.start()
        XCTAssertTrue(host.isListening)
        XCTAssertTrue(FileManager.default.fileExists(atPath: path))
        host.setEnabled(false)
        XCTAssertFalse(host.isListening)
        XCTAssertFalse(FileManager.default.fileExists(atPath: path))
        XCTAssertFalse(test.defaults.bool(forKey: AgentHost.defaultsKey))
    }
}
