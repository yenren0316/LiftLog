import XCTest

/// CHANGE_20 §4、CHANGE_21 §4：休息畫面的進出。休息中訓練畫面每次出現都先顯示休息畫面；
/// 「看訓練內容」或「下一組」卡片切到訓練內容（面板停在下一組），點上面的倒數條回到休息畫面；
/// 休息畫面和倒數條是同一份倒數，−15、+15、跳過立刻同步；跳過或休息結束時切到訓練內容、面板停在下一組
@MainActor
final class RestScreenUITests: XCTestCase {
    /// 完成一組 → 休息畫面；+15 → 看訓練內容（倒數條同一個時間）；倒數條 −15 → 點倒數條回到休息畫面（同一個時間）；
    /// 點「下一組」卡片 → 訓練內容、面板是第 2 組；再完成一組，按「跳過」→ 訓練內容、面板是第 3 組
    func testRestScreenAndBarShareTheCountdown() async throws {
        let app = try await startDemoWorkout()
        let complete = app.buttons["completeCurrentSet"]
        complete.tap()
        allowNotificationsIfAsked()

        let rest = app.descendants(matching: .any)["restScreen"].firstMatch
        XCTAssertTrue(rest.waitForExistence(timeout: 5), "完成一組之後換成休息畫面")
        let countdown = app.staticTexts["restScreenCountdown"]
        let next = app.descendants(matching: .any)["restNextSet"].firstMatch
        XCTAssertTrue(next.exists && next.label.contains("臥推") && next.label.contains("第 2／"), "下一組：\(next.label)")
        XCTAssertTrue(next.isHittable, "「下一組」卡片可以點")
        XCTAssertFalse(app.staticTexts["restCountdown"].exists, "休息畫面打開時，上面的倒數條收起來")
        try await Task.sleep(for: .seconds(1))
        attachScreenshot("V6_rest_screen")

        // 休息畫面 +15
        let before = seconds(countdown.label)
        app.buttons["加 15 秒"].tap()
        try await Task.sleep(for: .seconds(0.6))
        let afterPlus = seconds(countdown.label), plusReadAt = Date()
        XCTAssertGreaterThan(afterPlus, before + 10, "加 15 秒：\(countdown.label)")

        // 看訓練內容：倒數條是同一個時間
        app.buttons["restBack"].tap()
        XCTAssertTrue(rest.waitForNonExistence(timeout: 3), "「看訓練內容」切到訓練內容")
        let bar = app.staticTexts["restCountdown"]
        XCTAssertTrue(bar.waitForExistence(timeout: 3), "倒數條在最上面")
        assertSameCountdown(seconds(bar.label), afterPlus, readAt: plusReadAt, "倒數條和休息畫面同一份倒數：\(bar.label)")
        XCTAssertTrue(dot(app, "第 2 組", "目前這組").exists, "面板停在下一組（第 2 組）")

        // 倒數條 −15，點倒數條回到休息畫面：休息畫面也少了 15 秒
        app.buttons["-15"].tap()
        try await Task.sleep(for: .seconds(0.6))
        let afterMinus = seconds(bar.label), minusReadAt = Date()
        XCTAssertLessThan(afterMinus, afterPlus - 10, "倒數條 −15：\(bar.label)")
        attachScreenshot("V6_content_with_bar")
        bar.tap()
        XCTAssertTrue(rest.waitForExistence(timeout: 3), "點倒數條回到休息畫面")
        assertSameCountdown(seconds(countdown.label), afterMinus, readAt: minusReadAt, "休息畫面同步倒數條的 −15：\(countdown.label)")
        attachScreenshot("V6_back_to_rest")

        // 點「下一組」卡片：切到訓練內容，面板是第 2 組
        next.tap()
        XCTAssertTrue(rest.waitForNonExistence(timeout: 3), "點「下一組」卡片切到訓練內容")
        XCTAssertTrue(dot(app, "第 2 組", "目前這組").exists, "面板停在下一組（第 2 組）")

        // 倒數條的「跳過」：休息結束，畫面不變
        app.buttons["跳過"].tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 3), "跳過之後沒有倒數")

        // 再完成一組：休息畫面，按「跳過」切到訓練內容，面板是第 3 組
        XCTAssertTrue(complete.label.hasPrefix("完成第 2 組"), complete.label)
        complete.tap()
        XCTAssertTrue(rest.waitForExistence(timeout: 5), "再完成一組又是休息畫面")
        app.buttons["跳過休息"].tap()
        XCTAssertTrue(rest.waitForNonExistence(timeout: 3), "跳過之後切到訓練內容")
        XCTAssertFalse(app.staticTexts["restCountdown"].exists, "跳過之後沒有倒數")
        XCTAssertTrue(dot(app, "第 3 組", "目前這組").waitForExistence(timeout: 3), "面板停在下一組（第 3 組）")
        try await finish(app)
    }

    /// 休息中縮小訓練畫面，再從訓練中橫條打開：先顯示休息畫面
    func testReopeningDuringRestShowsTheRestScreen() async throws {
        let app = try await startDemoWorkout()
        app.buttons["completeCurrentSet"].tap()
        allowNotificationsIfAsked()
        let rest = app.descendants(matching: .any)["restScreen"].firstMatch
        XCTAssertTrue(rest.waitForExistence(timeout: 5))
        app.buttons["restBack"].tap()
        XCTAssertTrue(rest.waitForNonExistence(timeout: 3))

        app.buttons["縮小"].tap()
        let miniBar = app.buttons["workoutMiniBar"].firstMatch
        XCTAssertTrue(miniBar.waitForExistence(timeout: 5), "縮小成訓練中橫條")
        try await Task.sleep(for: .seconds(1))
        miniBar.tap()
        XCTAssertTrue(app.buttons["縮小"].waitForExistence(timeout: 5))
        XCTAssertTrue(rest.waitForExistence(timeout: 3), "休息中再打開訓練畫面，先顯示休息畫面")
        try await Task.sleep(for: .seconds(0.8))
        attachScreenshot("V6_reopen_rest")
        try await finish(app)
    }

    /// 休息畫面開著時休息結束：切到訓練內容，面板停在下一組（就算休息前在看別的動作）
    func testRestEndingShowsTheNextSet() async throws {
        let app = try await startDemoWorkout()
        app.buttons["completeCurrentSet"].tap()
        allowNotificationsIfAsked()
        let rest = app.descendants(matching: .any)["restScreen"].firstMatch
        XCTAssertTrue(rest.waitForExistence(timeout: 5))
        // 看訓練內容，展開跑步機，再點倒數條回到休息畫面
        app.buttons["restBack"].tap()
        let treadmill = app.descendants(matching: .any).matching(identifier: "collapsedExercise")
            .matching(NSPredicate(format: "label BEGINSWITH %@", "跑步機，")).firstMatch
        XCTAssertTrue(app.buttons["completeCurrentSet"].waitForExistence(timeout: 3))
        // 清單是 lazy 的：跑步機在畫面下面時，捲到之前這一列不存在
        for _ in 0..<6 where !(treadmill.exists && treadmill.isHittable) {
            app.swipeUp(velocity: .slow)
            try await Task.sleep(for: .seconds(0.4))
        }
        XCTAssertTrue(treadmill.exists, "要找到縮起來的跑步機")
        treadmill.tap()
        XCTAssertTrue(app.descendants(matching: .any)["panel-minutes"].firstMatch.waitForExistence(timeout: 3))
        app.staticTexts["restCountdown"].tap()
        XCTAssertTrue(rest.waitForExistence(timeout: 3))
        // 剩下不到 15 秒（−15 直到剩 15～30 秒，再等它結束）
        let countdown = app.staticTexts["restScreenCountdown"]
        for _ in 0..<12 where seconds(countdown.label) > 30 {
            app.buttons["減 15 秒"].tap()
            try await Task.sleep(for: .seconds(0.4))
        }
        let left = seconds(countdown.label)
        XCTAssertLessThanOrEqual(left, 30, countdown.label)
        XCTAssertTrue(rest.waitForNonExistence(timeout: TimeInterval(left + 8)), "休息結束切到訓練內容")
        XCTAssertTrue(app.descendants(matching: .any)["panel-weight"].firstMatch.waitForExistence(timeout: 3), "面板回到臥推")
        XCTAssertTrue(dot(app, "第 2 組", "目前這組").exists, "面板停在下一組（臥推第 2 組）")
        try await finish(app)
    }

    // MARK: - 共用

    private func startDemoWorkout() async throws -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-demoWorkout", "YES"])
        XCTAssertTrue(app.buttons["縮小"].waitForExistence(timeout: 15))
        let complete = app.buttons["completeCurrentSet"]
        XCTAssertTrue(complete.waitForExistence(timeout: 5))
        XCTAssertTrue(complete.label.hasPrefix("完成第 1 組"), complete.label)
        try await Task.sleep(for: .seconds(1.5))
        return app
    }

    private func finish(_ app: XCUIApplication) async throws {
        app.terminate()
        app.launchArguments = ["-discardActive", "YES"]
        app.launch()
        try await Task.sleep(for: .seconds(3))
    }

    /// 目前這組的進度圓點（CHANGE_20 §3）
    private func dot(_ app: XCUIApplication, _ label: String, _ value: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value == %@", label, value)).firstMatch
    }

    /// 同一份倒數：現在的讀數 = 之前的讀數 − 兩次讀數之間經過的時間（模擬器慢的時候中間會隔好幾秒）
    private func assertSameCountdown(_ now: Int, _ earlier: Int, readAt: Date, _ message: String) {
        XCTAssertEqual(Double(now), Double(earlier) - Date().timeIntervalSince(readAt), accuracy: 3, message)
    }

    /// 「1:29」「休息 1:29」→ 89
    private func seconds(_ text: String) -> Int {
        let digits = text.split(separator: " ").last.map(String.init) ?? text
        let parts = digits.split(separator: ":").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        return parts.reduce(0) { $0 * 60 + $1 }
    }
}
