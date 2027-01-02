import XCTest
@testable import YabaCore

final class TripCancelTests: XCTestCase {
    func testCodesMatchTheServerList() {
        XCTAssertEqual(
            PassengerCancelReason.list(for: .beforeAccept).map(\.code),
            ["WAIT_TOO_LONG", "CHANGED_MIND", "WRONG_LOCATION", "PRICE_TOO_HIGH", "OTHER"]
        )
        XCTAssertEqual(
            PassengerCancelReason.list(for: .afterAccept).map(\.code),
            [
                "CAPTAIN_TOO_FAR", "CAPTAIN_NOT_MOVING", "CAPTAIN_ASKED_CANCEL",
                "CAPTAIN_NO_ANSWER", "WRONG_LOCATION", "OTHER"
            ]
        )
    }

    func testStageFollowsTheTrip() {
        XCTAssertEqual(TripCancelStage(stage: .requested).rawValue, "before_accept")
        XCTAssertEqual(TripCancelStage(stage: .accepted).rawValue, "after_accept")
        XCTAssertEqual(TripCancelStage(stage: .arrived).rawValue, "after_accept")
    }

    func testOnlyTheOtherReasonTakesAShortNote() throws {
        let reasons = PassengerCancelReason.list(for: .beforeAccept)
        let other = try XCTUnwrap(reasons.last)
        XCTAssertEqual(other.note(from: "  تأخرت  "), "تأخرت")
        XCTAssertEqual(other.note(from: String(repeating: "س", count: 300))?.count, 250)
        XCTAssertNil(other.note(from: "   "))
        XCTAssertNil(reasons[0].note(from: "text"))
    }

    func testEveryReasonHasThreeLanguages() {
        for stage in [TripCancelStage.beforeAccept, .afterAccept] {
            for reason in PassengerCancelReason.list(for: stage) {
                let labels = [YabaAppLanguage.arabic, .english, .kurdish].map { reason.label(for: $0) }
                XCTAssertEqual(Set(labels).count, 3, reason.code)
                XCTAssertFalse(labels.contains(""), reason.code)
            }
        }
    }
}
