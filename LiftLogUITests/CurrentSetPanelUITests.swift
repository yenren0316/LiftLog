import XCTest

/// CHANGE_19 §3：訓練畫面的「目前這組」。示範訓練的第一個動作是臥推（推，上一次 55 kg × 8 的灰字預填）：
/// 左右拖曳重量轉盤、按 ＋、加次數，按「完成第 1 組」→ 表格的第 1 組打勾、記下的就是這個值，目前這組換成第 2 組
@MainActor
final class CurrentSetPanelUITests: XCTestCase {
    func testDialAndCompleteRecordTheCurrentSet() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-demoWorkout", "YES"])
        XCTAssertTrue(app.buttons["縮小"].waitForExistence(timeout: 15))
        try await Task.sleep(for: .seconds(1.5))

        let dial = app.descendants(matching: .any)["weightDial"].firstMatch
        XCTAssertTrue(dial.waitForExistence(timeout: 5), "目前這組有重量轉盤")
        XCTAssertTrue(app.staticTexts["第 1 組"].exists, "目前這組是第 1 組")
        let before = dial.value as? String ?? ""
        XCTAssertTrue(before.hasSuffix("公斤"), before)
        attachScreenshot("V3_workout_current_set")

        // 往左拖：加重
        let center = dial.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        center.press(forDuration: 0.05, thenDragTo: center.withOffset(CGVector(dx: -56, dy: 0)))
        try await Task.sleep(for: .seconds(0.6))
        let dragged = dial.value as? String ?? ""
        XCTAssertNotEqual(dragged, before, "往左拖要改重量")
        XCTAssertGreaterThan(kg(dragged), kg(before), "往左拖是加重：\(before) → \(dragged)")

        // ＋ 一格（槓鈴 2.5 kg）、次數 ＋1
        app.buttons["加 2.5 kg"].tap()
        try await Task.sleep(for: .seconds(0.4))
        let plus = dial.value as? String ?? ""
        XCTAssertEqual(kg(plus), kg(dragged) + 2.5, accuracy: 0.01, "＋ 是一格：\(dragged) → \(plus)")
        app.buttons["多一下"].tap()
        try await Task.sleep(for: .seconds(0.6))
        attachScreenshot("V3_workout_dialed")

        // 完成第 1 組：表格的第 1 組打勾，重量欄是轉盤的值
        let complete = app.buttons["completeCurrentSet"]
        XCTAssertTrue(complete.label.hasPrefix("完成第 1 組"), complete.label)
        complete.tap()
        allowNotificationsIfAsked()
        let check = app.buttons["臥推-1-check"]
        XCTAssertTrue(check.waitForExistence(timeout: 5))
        XCTAssertEqual(check.value as? String, "已完成", "按「完成第 1 組」和打勾一樣")
        let weight = app.textFields["臥推-1-weight"].value as? String ?? ""
        XCTAssertEqual(kg(weight), kg(plus), accuracy: 0.01, "記下來的是轉盤的值：\(weight)")
        XCTAssertTrue(app.staticTexts["第 2 組"].waitForExistence(timeout: 3), "目前這組換成第 2 組")
        try await Task.sleep(for: .seconds(0.6))
        attachScreenshot("V3_workout_after_complete")

        app.terminate()
        app.launchArguments = ["-discardActive", "YES"]
        app.launch()
        try await Task.sleep(for: .seconds(3))
    }

    /// 「57.5 公斤」→ 57.5
    private func kg(_ text: String) -> Double {
        Double(text.replacingOccurrences(of: "公斤", with: "").trimmingCharacters(in: .whitespaces)) ?? .nan
    }
}
