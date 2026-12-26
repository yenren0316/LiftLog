import XCTest

/// CHANGE_21 §3、§6：「上一次」後面是日期（今天、昨天、11/30、2025/11/30），「上次」沒有重量時寫次數
@MainActor
final class LastTimeUITests: XCTestCase {
    /// 日期的小字：今天、昨天、同一年「11/30」、不同年「2025/11/30」
    private let day = "(今天|昨天|[0-9]{1,2}/[0-9]{1,2}|[0-9]{4}/[0-9]{1,2}/[0-9]{1,2})"

    /// 面板的「上一次」帶日期；縮起來的腹肌滾輪（上次沒有重量）寫「上次 10 下」
    func testPanelAndCollapsedRowsShowDates() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-demoWorkout", "YES", "-demoWorkoutNames", "臥推,腹肌滾輪,跑步機"])
        XCTAssertTrue(app.buttons["縮小"].waitForExistence(timeout: 15))
        try await Task.sleep(for: .seconds(1.5))
        let previous = app.descendants(matching: .any)["previousSet"].firstMatch
        XCTAssertTrue(previous.waitForExistence(timeout: 5))
        XCTAssertTrue(matches(previous.label, "^上一次 55 × 8・\(day)$"), "面板的上一次：\(previous.label)")
        let collapsed = app.descendants(matching: .any).matching(identifier: "collapsedExercise")
        let wheel = collapsed.matching(NSPredicate(format: "label BEGINSWITH %@", "腹肌滾輪，")).firstMatch
        XCTAssertTrue(wheel.waitForExistence(timeout: 3), "腹肌滾輪縮成一列")
        XCTAssertTrue(matches(wheel.label, "上次 10 下・\(day)"), "腹肌滾輪：\(wheel.label)")
        XCTAssertFalse(wheel.label.contains("0 kg"), "沒有重量不寫 0 kg：\(wheel.label)")
        // 縮起來的跑步機：上次 N 分鐘
        let treadmill = collapsed.matching(NSPredicate(format: "label BEGINSWITH %@", "跑步機，")).firstMatch
        XCTAssertTrue(matches(treadmill.label, "上次 [0-9.]+ 分鐘・\(day)"), "跑步機：\(treadmill.label)")
        attachScreenshot("last_time_collapsed")

        app.terminate()
        app.launchArguments = ["-discardActive", "YES"]
        app.launch()
        try await Task.sleep(for: .seconds(3))
    }

    /// 編輯過去的訓練：表格還在，「上一次」欄帶日期
    func testPastWorkoutTableShowsDates() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-openSummary", "edit"])
        XCTAssertTrue(app.navigationBars["編輯訓練"].waitForExistence(timeout: 15), "打開編輯訓練")
        try await Task.sleep(for: .seconds(1.5))
        // 表格（組的 ✓）還在
        let checks = app.buttons.matching(NSPredicate(format: "identifier ENDSWITH '-check'"))
        XCTAssertGreaterThan(checks.count, 0, "編輯過去的訓練還是表格")
        XCTAssertFalse(app.descendants(matching: .any)["currentSetPanel"].firstMatch.exists, "編輯過去的訓練沒有面板")
        let dated = app.staticTexts.allElementsBoundByIndex.map(\.label).filter { matches($0, "・\(day)$") }
        XCTAssertFalse(dated.isEmpty, "「上一次」欄要帶日期：\(app.staticTexts.allElementsBoundByIndex.prefix(30).map(\.label))")
        attachScreenshot("V5_past_table_dates")
    }

    private func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}
