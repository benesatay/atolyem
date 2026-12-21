import XCTest
import Darwin
@testable import Atolyem
import AtolyemKit

final class StudioSlicerTests: XCTestCase {
    private var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }
    private func script(_ content: String) throws -> URL {
        let file = root.appendingPathComponent("mock-slicer")
        try ("#!/bin/sh\n" + content).write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions:0o700], ofItemAtPath: file.path)
        return file
    }
    func testAdapterPassesSourceAndProfilesAsArgumentsAndRequiresFreshOutput() async throws {
        let executable = try script("""
        printf '%s\\n' "$@" > '\(root.path)/args.txt'
        while [ "$#" -gt 0 ]; do
          case "$1" in --outputdir) out="$2"; shift;; esac
          shift
        done
        /bin/cp '\(Fixture.file("prepared.gcode.3mf"))' "$out/prepared_A1.3mf"
        """)
        let slicer = StudioSlicer(executable: executable, machineProfile: root.appendingPathComponent("A1.json"))
        let outputDir = root.appendingPathComponent("out")
        let source = URL(fileURLWithPath: Fixture.file("preparation.3mf"))
        let result = try await slicer.slice(source: source, profiles: [root.appendingPathComponent("1.json"),root.appendingPathComponent("2.json")], process: nil, plate: nil, outputDirectory: outputDir)
        XCTAssertEqual(try ThreeMF.plates(result.path).map(\.number), [1,2])
        let arguments = try String(contentsOf: root.appendingPathComponent("args.txt"), encoding: .utf8)
        XCTAssertTrue(arguments.contains("--slice\n0\n"))
        XCTAssertTrue(arguments.contains(source.path))
        XCTAssertFalse(arguments.contains("project_file"))
        // Değişiklik yokken işlem profili verilmez; Studio 3MF'in gömülü ayarlarını kullanır.
        XCTAssertTrue(arguments.contains("--load-settings\n\(root.path)/A1.json\n"))
        let processDir = root.appendingPathComponent("process")
        _ = try await slicer.slice(source: source, profiles: [], process: root.appendingPathComponent("process.json"), plate: 3, outputDirectory: processDir)
        let withProcess = try String(contentsOf: root.appendingPathComponent("args.txt"), encoding: .utf8)
        XCTAssertTrue(withProcess.contains("--load-settings\n\(root.path)/A1.json;\(root.path)/process.json\n"))
        XCTAssertTrue(withProcess.contains("--slice\n3\n"), "Seçilen plaka Studio'ya numarasıyla gider")
        do { _ = try await slicer.slice(source: source, profiles: [], process: nil, plate: nil, outputDirectory: outputDir); XCTFail("Eski çıktı kabul edilmemeli") }
        catch { XCTAssertTrue(ArchiveError.describe(error).contains("Eski dilimleme")) }
    }
    func testTimedOutProcessIsStoppedBeforeReturning() async throws {
        let executable = try script("trap '' TERM\nwhile :; do /bin/sleep 1; done\n")
        let slicer = StudioSlicer(executable: executable, machineProfile: root.appendingPathComponent("A1.json"), timeout: 0.05)
        do { _ = try await slicer.slice(source: root.appendingPathComponent("source.3mf"), profiles: [], process: nil, plate: nil, outputDirectory: root.appendingPathComponent("timeout")); XCTFail("Zaman aşımı bekleniyor") }
        catch { XCTAssertTrue(ArchiveError.describe(error).contains("zaman aşımı")) }
    }
    func testCancellationStopsMockChild() async throws {
        let signal = root.appendingPathComponent("started")
        let executable = try script("echo $$ > '\(signal.path)'\nwhile :; do /bin/sleep 1; done\n")
        let slicer = StudioSlicer(executable: executable, machineProfile: root.appendingPathComponent("A1.json"), timeout: 30)
        let directory = root.appendingPathComponent("cancelled"), source = root.appendingPathComponent("source.3mf")
        let task = Task { try await slicer.slice(source: source, profiles: [], process: nil, plate: nil, outputDirectory: directory) }
        let deadline = Date().addingTimeInterval(2)
        var startedPID: Int32?
        while startedPID == nil, Date() < deadline {
            if let text = try? String(contentsOf: signal, encoding: .utf8) { startedPID = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)) }
            if startedPID == nil { try await Task.sleep(nanoseconds: 5_000_000) }
        }
        guard let pid = startedPID, pid > 0 else { task.cancel(); return XCTFail("Sahte süreç başlamadı") }
        task.cancel()
        do { _ = try await task.value; XCTFail("İptal bekleniyor") }
        catch is CancellationError {} catch { XCTFail("Beklenmeyen hata: \(error)") }
        let reapDeadline = Date().addingTimeInterval(2)
        while Date() < reapDeadline {
            let status = Darwin.kill(pid, 0), errorCode = errno
            if status == -1, errorCode == ESRCH { return }
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        XCTFail("İptal edilen sahte süreç hâlâ mevcut")
    }
}
