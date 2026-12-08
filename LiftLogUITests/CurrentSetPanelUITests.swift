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
        // CHANGE_20 §3：每一組的進度圓點（目前這組是第 1 組；CHANGE_19 是文字「第 1 組」）、「上一次」、「接下來」
        let dots = app.descendants(matching: .any).matching(identifier: "setDots").firstMatch
        XCTAssertTrue(dots.exists, "要有組的進度圓點")
        XCTAssertTrue(dot(app, "第 1 組", "目前這組").exists, "目前這組是第 1 組")
        let previous = app.descendants(matching: .any)["previousSet"].firstMatch
        XCTAssertTrue(previous.exists && previous.label.hasPrefix("上一次 "), "要有「上一次」：\(previous.label)")
        let upNext = app.buttons["upNext"]
        XCTAssertTrue(upNext.exists && upNext.label.contains("輔助引體向上"), "接下來是輔助引體向上：\(upNext.label)")
        let before = dial.value as? String ?? ""
        XCTAssertTrue(before.hasSuffix("公斤"), before)
        attachScreenshot("V3_workout_current_set")

        // 往左拖：加重（模擬器偶爾漏掉手勢：沒變時再拖一次）
        let center = dial.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        var dragged = before
        for _ in 0..<2 where dragged == before {
            center.press(forDuration: 0.05, thenDragTo: center.withOffset(CGVector(dx: -56, dy: 0)))
            try await Task.sleep(for: .seconds(0.6))
            dragged = dial.value as? String ?? ""
        }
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
        // CHANGE_20 §4：完成之後換成休息畫面，「看訓練內容」回到訓練畫面
        let back = app.buttons["restBack"]
        XCTAssertTrue(back.waitForExistence(timeout: 5), "完成一組之後是休息畫面")
        back.tap()
        XCTAssertTrue(dot(app, "第 2 組", "目前這組").waitForExistence(timeout: 3), "目前這組換成第 2 組")
        XCTAssertTrue(dot(app, "第 1 組", "已完成").exists, "第 1 組的圓點是已完成")
        try await Task.sleep(for: .seconds(0.6))
        attachScreenshot("V3_workout_after_complete")
        // 表格在目前這組下面（休息時上面還有倒數）：捲到第 1 組
        let check = app.buttons["臥推-1-check"]
        app.scrollIntoView(check)
        XCTAssertTrue(check.waitForExistence(timeout: 5))
        XCTAssertEqual(check.value as? String, "已完成", "按「完成第 1 組」和打勾一樣")
        let weight = app.textFields["臥推-1-weight"].value as? String ?? ""
        XCTAssertEqual(kg(weight), kg(plus), accuracy: 0.01, "記下來的是轉盤的值：\(weight)")

        app.terminate()
        app.launchArguments = ["-discardActive", "YES"]
        app.launch()
        try await Task.sleep(for: .seconds(3))
    }

    /// 進度圓點的一顆（label「第 1 組」、value「已完成／目前這組／還沒做」）
    private func dot(_ app: XCUIApplication, _ label: String, _ value: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value == %@", label, value)).firstMatch
    }

    /// 「57.5 公斤」→ 57.5
    private func kg(_ text: String) -> Double {
        Double(text.replacingOccurrences(of: "公斤", with: "").trimmingCharacters(in: .whitespaces)) ?? .nan
    }
}
