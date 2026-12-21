import XCTest
@testable import AtolyemKit
@testable import Atolyem

final class RunningPrintTests: XCTestCase {
    private func job(_ id: String, state: String, started: String, version: String?) -> PrintJob {
        PrintJob(id: id, version_id: version, project: "Kanca", variant: "Uzun", number: 2, state: state, started: started,
                 link_evidence: "sent_from_app", filaments: [JobFilament(filament_id: "b", plate: 1), JobFilament(filament_id: "gone", plate: 1)])
    }

    func testRunningJobIsTheLatestLinkedJobWhileThePrinterPrints() {
        let jobs = [job("old", state: "FINISH", started: "1", version: "v0"), job("studio", state: "RUNNING", started: "3", version: nil),
                    job("live", state: "RUNNING", started: "2", version: "v1")]
        var report = PrinterReport()
        report.gcode_state = "PAUSE"
        let running = RunningPrint.job(jobs: jobs, report: report)
        XCTAssertEqual(running?.id, "live", "sürüme bağlanmamış iş atlanır")
        XCTAssertEqual(running.map(RunningPrint.versionName), "Kanca · Uzun · V2")
        report.gcode_state = "IDLE"
        XCTAssertNil(RunningPrint.job(jobs: jobs, report: report))
    }

    func testSpoolsAreTheJobsSpoolsFoundInStock() {
        let stock = [Filament(id: "b", brand: "Porima", material: "PETG", color: "", hex: "1A1A1A", profile: "", created: "", label: "Siyah 2")]
        let lines = RunningPrint.spools(job("live", state: "RUNNING", started: "1", version: "v1"), inventory: stock)
        XCTAssertEqual(lines, [.init(label: "PETG · Siyah 2", hex: "1A1A1A")], "stokta olmayan makara satır olmaz")
    }

    func testFinishTimeNamesTheDayWhenItIsNotToday() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 3 * 3600))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 22, hour: 20)))
        XCTAssertEqual(JobState.finish(105, now: now, calendar: calendar), "21:45")
        XCTAssertEqual(JobState.finish(300, now: now, calendar: calendar), "yarın 01:00")
        XCTAssertEqual(JobState.finish(3_000, now: now, calendar: calendar), "Salı 22:00")
        XCTAssertEqual(JobState.remainingText(105, now: now, calendar: calendar), "· \(JobState.remaining(105)) kaldı · bitiş 21:45")
    }
}
