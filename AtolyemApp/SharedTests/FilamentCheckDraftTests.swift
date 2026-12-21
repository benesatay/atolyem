import XCTest
@testable import Atolyem

final class FilamentCheckDraftTests: XCTestCase {
    func testKnownColorIsPrefilledButStatusMustBeAnsweredEveryTime() {
        var draft = FilamentCheckDraft(StoredFilament(id: "spool", brand: "Porima", material: "PLA", color: "Siyah", hex: "000000", profile: ""))
        XCTAssertEqual(draft.color, "Siyah")
        XCTAssertFalse(draft.isComplete)
        draft.empty = false
        XCTAssertTrue(draft.isComplete)
        draft.empty = true
        draft.color = " "
        XCTAssertFalse(draft.isComplete)
    }
    func testOldRecordsWithoutStatusRemainReadable() throws {
        let data = Data(#"{"id":"f","brand":"Porima","material":"PLA","color":"","hex":"","profile":""}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(StoredFilament.self, from: data).statusTitle, "Kullanılabilir")
        let spool = try JSONDecoder().decode(StoredFilament.self, from: data).spool
        XCTAssertNil(spool.remaining, "gram alanından önce yazılan makaranın kalanı bilinmez")
        XCTAssertFalse(spool.remainingApprox)
    }
}
