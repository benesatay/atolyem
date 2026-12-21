import XCTest
@testable import Atolyem
@testable import AtolyemKit

/// Kit PB-12: arşiv geçici bir Git deposu, uzak ucu yerel bir bare depodur; gerçek arşive ve ağa gidilmez.
@MainActor
final class ArchiveRetentionTests: XCTestCase {
    private var test: TestApp!
    private var origin: URL?

    override func setUp() async throws {
        test = TestApp()
    }

    override func tearDown() async throws {
        test.tearDown()
        if let origin { try? FileManager.default.removeItem(at: origin) }
    }

    private var root: String { test.model.root ?? "" }

    @discardableResult
    private func git(_ arguments: String..., in directory: String? = nil) throws -> String {
        let process = Process(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-c", "core.hooksPath=/dev/null", "-c", "commit.gpgsign=false", "-c", "user.name=test", "-c", "user.email=test"] + arguments
        process.currentDirectoryURL = URL(fileURLWithPath: directory ?? root)
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw ArchiveError("git " + arguments.joined(separator: " ")) }
        return String(decoding: data, as: UTF8.self)
    }

    private func startTrackedArchive() async throws {
        try await test.startArchive()
        let origin = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".git")
        self.origin = origin
        try git("init", "-q", "--bare", origin.path, in: FileManager.default.temporaryDirectory.path)
        try git("init", "-q", "-b", "master")
        try git("remote", "add", "origin", origin.path)
        try commitAndPush()
        try git("branch", "-q", "--set-upstream-to=origin/master")
    }

    private func commitAndPush() throws {
        try git("add", "-A")
        try git("commit", "-q", "--allow-empty", "-m", "yedek")
        try git("push", "-q", "origin", "HEAD:master")
        try git("fetch", "-q", "origin")
    }

    private func importVersions(_ count: Int) async throws -> [ArchiveVersion] {
        var versions: [ArchiveVersion] = []
        for _ in 0..<count {
            versions.append(try await test.importVersion(model: Fixture.file("model.3mf"), sliced: Fixture.file("plates.gcode.3mf")))
        }
        return versions
    }

    private func job(_ version: ArchiveVersion, _ state: String, ended: String) -> PrintJob {
        PrintJob(id: UUID().uuidString, version_id: version.id, project: version.project, variant: version.variant, number: version.number,
                 state: state, started: ended, ended: ended, link_evidence: "printer_file")
    }

    private func folder(of version: ArchiveVersion) async throws -> String {
        try await test.model.archive { try $0.gitPath(of: version) }
    }

    private func enable() {
        test.defaults.set(true, forKey: ArchiveRetention.defaultsKey)
    }

    private var gitignore: String {
        (try? String(contentsOfFile: root + "/.gitignore", encoding: .utf8)) ?? ""
    }

    func testOlderVersionIsRemovedOnlyAfterTheNewLatestIsPushedAndItsPrintHistoryStays() async throws {
        try await startTrackedArchive()
        let versions = try await importVersions(3)
        let old = job(versions[0], "FINISH", ended: "2026-12-01T12:00:00+03:00")
        test.put(jobs: [old, job(versions[1], "FINISH", ended: "2026-12-02T12:00:00+03:00")])
        let oldFolder = root + "/" + (try await folder(of: versions[0]))
        let latestFolder = try await folder(of: versions[1]), draftFolder = try await folder(of: versions[2])
        enable()
        let retention = ArchiveRetention(app: test.model, defaults: test.defaults)

        await retention.run()
        XCTAssertTrue(gitignore.contains("!/" + latestFolder + "/"))
        XCTAssertFalse(gitignore.contains(draftFolder))
        XCTAssertTrue(FileManager.default.fileExists(atPath: oldFolder), "Yeni son sürüm push edilmeden eski sürüm silinmez")
        XCTAssertEqual(test.model.versions.count, 3)

        try commitAndPush()
        XCTAssertTrue(try git("ls-tree", "-r", "--name-only", "origin/master", "--", draftFolder).isEmpty, "Basılmamış sürüm Git'e girmez")
        await retention.run(now: Date().addingTimeInterval(601))

        XCTAssertFalse(FileManager.default.fileExists(atPath: oldFolder))
        XCTAssertEqual(Set(test.model.versions.map(\.id)), [versions[1].id, versions[2].id])
        XCTAssertTrue(test.model.data.jobs.contains { $0.id == old.id && $0.version_id == versions[0].id })
        let cleanup = try XCTUnwrap(test.model.data.cleanups.first)
        XCTAssertTrue(cleanup.isRetention)
        XCTAssertTrue(CleanupText.title(cleanup).hasPrefix("Eski sürümler · "))
        XCTAssertNil(test.model.feedback.error)
    }

    func testUnpushedChangeInTheLatestVersionBlocksRemoval() async throws {
        try await startTrackedArchive()
        let versions = try await importVersions(2)
        test.put(jobs: [job(versions[1], "FINISH", ended: "2026-12-02T12:00:00+03:00")])
        let oldFolder = root + "/" + (try await folder(of: versions[0]))
        let latestFolder = try await folder(of: versions[1])
        enable()
        let retention = ArchiveRetention(app: test.model, defaults: test.defaults)
        await retention.run()
        try commitAndPush()
        try "değişti".write(toFile: root + "/" + latestFolder + "/not.txt", atomically: true, encoding: .utf8)

        await retention.run(now: Date().addingTimeInterval(601))

        XCTAssertTrue(FileManager.default.fileExists(atPath: oldFolder), "Son sürümün push edilmemiş değişikliği varken silme yapılmaz")
        XCTAssertEqual(test.model.versions.count, 2)
    }

    func testDisabledRetentionLeavesTheArchiveAlone() async throws {
        try await startTrackedArchive()
        let versions = try await importVersions(2)
        test.put(jobs: [job(versions[1], "FINISH", ended: "2026-12-02T12:00:00+03:00")])
        try commitAndPush()

        await ArchiveRetention(app: test.model, defaults: test.defaults).run(now: Date().addingTimeInterval(601))

        XCTAssertFalse(FileManager.default.fileExists(atPath: root + "/.gitignore"))
        XCTAssertEqual(test.model.versions.count, 2)
    }

    func testRetentionIsReleasedAfterItsRun() async throws {
        try await startTrackedArchive()
        let versions = try await importVersions(2)
        test.put(jobs: [job(versions[1], "FINISH", ended: "2026-12-02T12:00:00+03:00")])
        enable()
        var retention: ArchiveRetention? = ArchiveRetention(app: test.model, defaults: test.defaults)
        weak var released = retention
        await retention?.run()
        XCTAssertFalse(gitignore.isEmpty)
        retention = nil
        await Task.yield()
        XCTAssertNil(released)
    }
}
