import XCTest

/// CHANGE_19 §2：「下一次」卡的輪替環。示範資料的下一次是 ME 下肢（新的一輪）；點其他日型在環下面預覽它的下次主項，
/// 再點一次或點「下一次」收起
@MainActor
final class RotationRingUITests: XCTestCase {
    func testTappingADayTypePreviewsItsNextMain() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-startTab", "0"])
        let next = app.buttons["nextCard"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 15))
        try await Task.sleep(for: .seconds(1))
        let meLower = app.buttons["ringNode-meLower"], meUpper = app.buttons["ringNode-meUpper"]
        let deUpper = app.buttons["ringNode-deUpper"]
        let details = app.buttons["planDetails"].firstMatch
        XCTAssertFalse(meLower.exists, "首頁預設收合輪替環")
        XCTAssertGreaterThanOrEqual(details.frame.height, 44)
        details.tap()
        XCTAssertTrue(meLower.waitForExistence(timeout: 3))
        XCTAssertTrue(meLower.exists && meUpper.exists && deUpper.exists, "環上有四個日型")
        XCTAssertEqual(meLower.value as? String, "下一次")
        XCTAssertEqual(deUpper.value as? String, "這一輪還沒練")
        XCTAssertTrue(next.label.contains("ME 下肢") && next.label.contains("查看菜單"), next.label)
        attachScreenshot("V2_today_ring")

        // DE 上肢：臥推（速度）昨天練過，下次是借力推舉（CHANGE_18 的 48 小時規則）
        deUpper.tap()
        let preview = app.descendants(matching: .any)["ringPreview"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 3), "點日型要出現預覽")
        XCTAssertTrue(preview.label.contains("DE 上肢") && preview.label.contains("借力推舉"), preview.label)
        XCTAssertTrue(deUpper.isSelected, "預覽中的日型是選取的狀態")
        try await Task.sleep(for: .seconds(0.6))
        attachScreenshot("V2_today_ring_preview")
        // 再點一次收起
        deUpper.tap()
        XCTAssertTrue(preview.waitForNonExistence(timeout: 3), "再點一次收起")

        // 換一個日型，點「下一次」也收起
        meUpper.tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 3))
        XCTAssertTrue(preview.label.contains("ME 上肢") && preview.label.contains("肩推"), preview.label)
        meLower.tap()
        XCTAssertTrue(preview.waitForNonExistence(timeout: 3), "點「下一次」收起")

        details.tap()
        XCTAssertTrue(meLower.waitForNonExistence(timeout: 3))
        // 「查看菜單」照舊打開建立菜單
        next.tap()
        XCTAssertTrue(app.buttons["planStart"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["closePlan"].firstMatch.tap()
    }
}
