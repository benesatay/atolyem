import Foundation
import AtolyemKit

struct StudioSlicer: PreparationSlicer {
    let executable: URL
    let machineProfile: URL?
    let timeout: TimeInterval
    init(executable: URL = ExternalLinks.bambuStudioExecutable, machineProfile: URL? = nil, timeout: TimeInterval = 15 * 60) {
        self.executable = executable; self.machineProfile = machineProfile; self.timeout = timeout
    }
    func slice(source: URL, profiles: [URL], process processProfile: URL?, plate: Int?, outputDirectory: URL) async throws -> URL {
        let runner = StudioProcessRun()
        return try await withTaskCancellationHandler {
            try await Task.detached {
                guard FileManager.default.isExecutableFile(atPath: executable.path) else { throw ArchiveError("Bambu Studio kurulu değil.") }
                guard let machineProfile, (profiles + [machineProfile] + (processProfile.map { [$0] } ?? [])).allSatisfy({ !$0.path.contains(";") }) else {
                    throw ArchiveError("A1 yazıcı, işlem veya filament profili geçersiz.")
                }
                try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
                let output = outputDirectory.appendingPathComponent("prepared_A1.3mf")
                guard !FileManager.default.fileExists(atPath: output.path) else { throw ArchiveError("Eski dilimleme çıktısı var; yeni hazırlık başlatın.") }
                let process = Process()
                process.executableURL = executable
                // İşlem profili verilirse sistem değerleri gömülü ayarların yerine geçer; yalnız ayar değiştirildiyse verilir.
                let settings = ([machineProfile] + (processProfile.map { [$0] } ?? [])).map(\.path).joined(separator: ";")
                process.arguments = ["--load-settings", settings, "--load-filaments", profiles.map(\.path).joined(separator: ";"),
                                     "--slice", String(plate ?? 0), "--export-3mf", output.lastPathComponent, "--outputdir", outputDirectory.path, source.path]
                let log = outputDirectory.appendingPathComponent("slicer.log")
                FileManager.default.createFile(atPath: log.path, contents: nil, attributes: [.posixPermissions: 0o600])
                let handle = try FileHandle(forWritingTo: log)
                defer { try? handle.close() }
                process.standardOutput = handle; process.standardError = handle
                try runner.run(process, timeout: timeout)
                guard FileManager.default.fileExists(atPath: output.path) else { throw ArchiveError("Dilimleyici çıktı üretmedi.") }
                try A1OutputMetadata.normalize(output, machine: machineProfile, runner: runner)
                return output
            }.value
        } onCancel: { runner.cancel() }
    }
}
