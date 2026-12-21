import XCTest
import AtolyemKit
@testable import Atolyem

final class A1OutputMetadataTests: XCTestCase {
    private var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }
    private func entries(_ file: URL) throws -> [String: Data] {
        func unzip(_ arguments: [String]) throws -> Data {
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
            process.arguments = arguments
            process.standardOutput = pipe
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return data
        }
        let names = String(decoding: try unzip(["-Z1", file.path]), as: UTF8.self).split(separator: "\n").map(String.init)
        return try Dictionary(uniqueKeysWithValues: names.map { ($0, try unzip(["-p", file.path, $0])) })
    }

    func testOnlyRepairsBlankIdentityForVerifiedA1ProfileAndPreservesSource() throws {
        let source = Fixture.file("a1-missing-model.gcode.3mf")
        let sourceSHA = try ThreeMF.validate(source, sliced: true)
        let output = root.appendingPathComponent("output.3mf")
        try FileManager.default.copyItem(atPath: source, toPath: output.path)
        let machine = root.appendingPathComponent("A1.json")
        try Data(#"{"printer_model":"Bambu Lab A1","nozzle_diameter":["0.4"]}"#.utf8).write(to: machine)
        XCTAssertEqual(try ThreeMF.printerModels(output.path), [1: "", 2: ""])
        let before = try ThreeMF.plates(output.path), beforeEntries = try entries(output)
        try A1OutputMetadata.normalize(output, machine: machine, runner: StudioProcessRun())
        XCTAssertNoThrow(try ThreeMF.validateA1Printer(output.path))
        XCTAssertEqual(try ThreeMF.plates(output.path), before)
        var afterEntries = try entries(output)
        let metadata = "Metadata/slice_info.config"
        XCTAssertTrue(beforeEntries.keys.contains { $0.hasSuffix(".gcode") } && beforeEntries.keys.contains("3D/3dmodel.model"))
        XCTAssertEqual(String(decoding: try XCTUnwrap(afterEntries.removeValue(forKey: metadata)), as: UTF8.self),
                       String(decoding: try XCTUnwrap(beforeEntries[metadata]), as: UTF8.self)
                        .replacingOccurrences(of: #"key="printer_model_id" value="""#, with: #"key="printer_model_id" value="N2S""#))
        XCTAssertEqual(afterEntries, beforeEntries.filter { $0.key != metadata })
        XCTAssertEqual(try ThreeMF.validate(source, sliced: true), sourceSHA)
    }

    func testDoesNotRelabelDifferentPrinter() throws {
        let source = Fixture.file("a1-wrong-model.gcode.3mf")
        let hash = try ThreeMF.validate(source, sliced: true)
        XCTAssertThrowsError(try A1OutputMetadata.normalize(URL(fileURLWithPath: source), machine: root.appendingPathComponent("A1.json"), runner: StudioProcessRun()))
        XCTAssertEqual(try ThreeMF.validate(source, sliced: true), hash)
    }
}
