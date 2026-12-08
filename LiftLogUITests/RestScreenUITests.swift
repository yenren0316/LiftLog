import XCTest

/// CHANGE_20 §4：在訓練畫面完成一組，畫面換成休息（倒數環、−15／+15／跳過、下一組）。
/// 「看訓練內容」回到訓練畫面，倒數照舊在最上面；再完成一組，按「跳過」回到訓練畫面、倒數結束
@MainActor
final class RestScreenUITests: XCTestCase {
    func testCompletingASetShowsTheRestScreen() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-demoWorkout", "YES"])
        XCTAssertTrue(app.buttons["縮小"].waitForExistence(timeout: 15))
        try await Task.sleep(for: .seconds(1.5))
        let complete = app.buttons["completeCurrentSet"]
        XCTAssertTrue(complete.waitForExistence(timeout: 5))
        XCTAssertTrue(complete.label.hasPrefix("完成第 1 組"), complete.label)
        complete.tap()
        allowNotificationsIfAsked()

        // 休息畫面：倒數、下一組是臥推第 2 組；上面的倒數橫條收起來
        let rest = app.descendants(matching: .any)["restScreen"].firstMatch
        XCTAssertTrue(rest.waitForExistence(timeout: 5), "完成一組之後換成休息畫面")
        let countdown = app.staticTexts["restScreenCountdown"]
        XCTAssertTrue(countdown.exists, "要有倒數")
        let next = app.descendants(matching: .any)["restNextSet"].firstMatch
        XCTAssertTrue(next.exists && next.label.contains("臥推") && next.label.contains("第 2／"), "下一組：\(next.label)")
        XCTAssertFalse(app.staticTexts["restCountdown"].exists, "休息畫面打開時，上面的倒數橫條收起來")
        try await Task.sleep(for: .seconds(1))
        attachScreenshot("V4_rest_screen")

        // +15：剩下的時間變多
        let before = seconds(countdown.label)
        app.buttons["加 15 秒"].tap()
        try await Task.sleep(for: .seconds(0.6))
        let after = seconds(countdown.label)
        XCTAssertGreaterThan(after, before + 10, "加 15 秒：\(countdown.label)")

        // 看訓練內容：回到訓練畫面，倒數在最上面
        app.buttons["restBack"].tap()
        XCTAssertTrue(rest.waitForNonExistence(timeout: 3), "「看訓練內容」回到訓練畫面")
        XCTAssertTrue(app.staticTexts["restCountdown"].waitForExistence(timeout: 3), "倒數照舊在最上面")
        XCTAssertTrue(dot(app, "第 1 組", "已完成").exists, "第 1 組已完成")
        XCTAssertTrue(dot(app, "第 2 組", "目前這組").exists, "目前這組是第 2 組")
        attachScreenshot("V4_rest_back_to_workout")

        // 再完成一組：休息畫面，按「跳過」回到訓練畫面、倒數結束
        XCTAssertTrue(complete.label.hasPrefix("完成第 2 組"), complete.label)
        complete.tap()
        XCTAssertTrue(rest.waitForExistence(timeout: 5), "再完成一組又是休息畫面")
        app.buttons["跳過休息"].tap()
        XCTAssertTrue(rest.waitForNonExistence(timeout: 3), "跳過之後回到訓練畫面")
        XCTAssertFalse(app.staticTexts["restCountdown"].exists, "跳過之後沒有倒數")
        XCTAssertTrue(dot(app, "第 2 組", "已完成").waitForExistence(timeout: 3), "第 2 組已完成")

        app.terminate()
        app.launchArguments = ["-discardActive", "YES"]
        app.launch()
        try await Task.sleep(for: .seconds(3))
    }

    /// 目前這組的進度圓點（CHANGE_20 §3）
    private func dot(_ app: XCUIApplication, _ label: String, _ value: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value == %@", label, value)).firstMatch
    }

    /// 「1:29」→ 89
    private func seconds(_ text: String) -> Int {
        let parts = text.split(separator: ":").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        return parts.reduce(0) { $0 * 60 + $1 }
    }
}
