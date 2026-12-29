import XCTest
@testable import YabaCore

final class SupportChatTests: XCTestCase {
    func testSupportVsUserClassificationAndDeduplication() {
        let supportMsg = SupportMessageItem(
            id: "m1",
            ticketId: "t1",
            senderId: "admin-1",
            isStaff: true,
            isFromSupport: true,
            senderRole: "support",
            body: "مرحباً بك",
            createdAt: "2026-12-30T00:00:00Z",
            isAutoReply: false
        )
        let userMsg = SupportMessageItem(
            id: "m2",
            ticketId: "t1",
            senderId: "user-1",
            isStaff: false,
            isFromSupport: false,
            senderRole: "passenger",
            body: "مرحبا",
            createdAt: "2026-12-30T00:01:00Z",
            isAutoReply: false
        )

        XCTAssertTrue(supportMsg.isSupportMessage)
        XCTAssertFalse(userMsg.isSupportMessage)

        let merged = SupportMessageItem.mergedDeduplicated(
            existing: [supportMsg],
            incoming: [supportMsg, userMsg]
        )
        XCTAssertEqual(merged.count, 2)
        XCTAssertEqual(merged.map(\.id), ["m1", "m2"])
    }
}
