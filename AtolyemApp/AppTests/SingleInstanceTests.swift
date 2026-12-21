import XCTest
@testable import Atolyem

final class SingleInstanceTests: XCTestCase {
    private let bundleID = "local.atolyem.mac"

    func testSecondLaunchFindsRunningCopy() {
        let running = [SingleInstance.Instance(pid: 10, bundleID: bundleID), SingleInstance.Instance(pid: 20, bundleID: bundleID)]
        XCTAssertEqual(SingleInstance.other(in: running, bundleID: bundleID, current: 20), running[0])
    }

    func testOnlyCopyContinues() {
        let running = [SingleInstance.Instance(pid: 20, bundleID: bundleID)]
        XCTAssertNil(SingleInstance.other(in: running, bundleID: bundleID, current: 20))
    }

    func testOtherAppsAreIgnored() {
        let running = [SingleInstance.Instance(pid: 10, bundleID: "local.atolyem.ios"), SingleInstance.Instance(pid: 11, bundleID: nil)]
        XCTAssertNil(SingleInstance.other(in: running, bundleID: bundleID, current: 20))
        XCTAssertNil(SingleInstance.other(in: [SingleInstance.Instance(pid: 10, bundleID: nil)], bundleID: nil, current: 20))
    }
}
