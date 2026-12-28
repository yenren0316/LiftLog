import XCTest

/// CHANGE_25：訓練報告。從歷程的 ⋯ 打開、四種區間、輸入文字、系統分享、複製、沒有訓練的區間
@MainActor
final class TrainingReportUITests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }()

    /// 「2026/11/30～2026/12/27」：到今天為止的 days 天
    private func periodText(days: Int) -> String {
        func text(_ date: Date) -> String {
            let c = calendar.dateComponents([.year, .month, .day], from: date)
            return String(format: "%04d/%02d/%02d", c.year!, c.month!, c.day!)
        }
        return text(calendar.date(byAdding: .day, value: 1 - days, to: .now)!) + "～" + text(.now)
    }

    /// 直接打開報告；range 指定區間（不受上次選的影響）
    private func openReport(range: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-startTab", "1", "-openReport", "YES", "-reportRange", range])
        XCTAssertTrue(app.navigationBars["訓練報告"].waitForExistence(timeout: 15), "要打開訓練報告")
        XCTAssertTrue(app.staticTexts["reportPeriod"].waitForExistence(timeout: 10), "要算出報告")
        return app
    }

    private func waitForPeriod(_ text: String, in app: XCUIApplication, timeout: TimeInterval = 5) async -> Bool {
        let deadline = Date.now.addingTimeInterval(timeout)
        while Date.now < deadline {
            if app.staticTexts["reportPeriod"].label == text { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return app.staticTexts["reportPeriod"].label == text
    }

    private func message(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["reportMessage"].firstMatch
    }

    /// 系統分享：不同版本的識別碼不一樣，任何一個出現就算
    private func shareSheetAppears(in app: XCUIApplication, timeout: TimeInterval = 10) async -> Bool {
        let candidates = [app.otherElements["ActivityListView"], app.navigationBars["UIActivityContentView"],
                          app.descendants(matching: .any)["ShareSheet.RemoteContainerView"]].map(\.firstMatch)
        let deadline = Date.now.addingTimeInterval(timeout)
        while Date.now < deadline {
            if candidates.contains(where: \.exists) { return true }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return false
    }

    /// 從 ⋯ 打開；2 週、4 週、8 週的日期都到今天，自訂有兩個日期；關掉再打開記住上次選的
    func testOpensFromTheMenuAndSwitchesRanges() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-startTab", "1"])
        let more = app.buttons["更多"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 15))
        try await Task.sleep(for: .seconds(1))
        more.tap()
        let item = app.buttons["訓練報告"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "⋯ 裡要有「訓練報告」")
        let backfill = app.buttons["補登訓練"].firstMatch
        XCTAssertTrue(backfill.exists && backfill.frame.midY < item.frame.midY, "放在「補登訓練」下面")
        item.tap()
        XCTAssertTrue(app.navigationBars["訓練報告"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["reportPeriod"].waitForExistence(timeout: 10))

        for (title, days) in [("2 週", 14), ("8 週", 56), ("4 週", 28)] {
            app.segmentedControls.buttons[title].tap()
            let expected = periodText(days: days)
            let updated = await waitForPeriod(expected, in: app)
            XCTAssertTrue(updated, "\(title)：要是 \(expected)，畫面是 \(app.staticTexts["reportPeriod"].label)")
            XCTAssertTrue(app.staticTexts["\(days) 天"].exists, "\(title)：要寫 \(days) 天")
        }
        attachScreenshot("V1_report_4weeks")

        XCTAssertFalse(app.descendants(matching: .any)["reportFirstDay"].firstMatch.exists, "預設區間沒有日期選擇")
        app.segmentedControls.buttons["自訂"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["reportFirstDay"].firstMatch.waitForExistence(timeout: 5), "自訂要有開始日")
        XCTAssertTrue(app.descendants(matching: .any)["reportLastDay"].firstMatch.exists, "自訂要有結束日")

        app.buttons["closeReport"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["訓練報告"].waitForNonExistence(timeout: 5), "左上角的關閉")
        more.tap()
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.tap()
        XCTAssertTrue(app.descendants(matching: .any)["reportFirstDay"].firstMatch.waitForExistence(timeout: 5), "記住上次選的「自訂」")
        // 還原成預設，不影響其他測試
        app.segmentedControls.buttons["4 週"].tap()
        let restored = await waitForPeriod(periodText(days: 28), in: app)
        XCTAssertTrue(restored)
    }

    /// 卡片的內容能捲動看完：示範資料的 4 週有 ME 主項、四種日型、其他
    func testCardShowsTheSummary() async throws {
        continueAfterFailure = false
        let app = openReport(range: "4")
        for text in ["訓練天數", "體重變化", "日型次數", "傳統硬舉", "臥推", "ME 下肢", "DE 上肢", "其他"] {
            let element = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
            app.scrollIntoView(element)
            XCTAssertTrue(element.exists, "卡片要有「\(text)」")
        }
        attachScreenshot("V1_report_4weeks_scrolled")
    }

    /// 自訂區間：兩個日期都包含在內
    func testCustomRange() async throws {
        continueAfterFailure = false
        func iso(_ daysAgo: Int) -> String {
            let c = calendar.dateComponents([.year, .month, .day], from: calendar.date(byAdding: .day, value: -daysAgo, to: .now)!)
            return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
        }
        let app = openReport(range: iso(9) + "," + iso(0))
        XCTAssertTrue(app.segmentedControls.buttons["自訂"].isSelected)
        let updated = await waitForPeriod(periodText(days: 10), in: app)
        XCTAssertTrue(updated && app.staticTexts["10 天"].exists, app.staticTexts["reportPeriod"].label)
        XCTAssertTrue(app.descendants(matching: .any)["reportFirstDay"].firstMatch.exists
                      && app.descendants(matching: .any)["reportLastDay"].firstMatch.exists, "要有開始日和結束日")
        try await Task.sleep(for: .seconds(0.8))
        attachScreenshot("V2_report_custom")
    }

    /// 輸入文字、收鍵盤、分享、複製
    func testMessageShareAndCopy() async throws {
        continueAfterFailure = false
        let app = openReport(range: "4")
        let field = message(in: app)
        app.scrollIntoView(field, tries: 6)
        XCTAssertTrue(field.exists && field.isHittable, "要捲得到輸入框")
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "點輸入框要打開鍵盤")
        let placeholder = field.value as? String
        field.typeText("左肩推的時候有點緊")
        try await Task.sleep(for: .seconds(0.8))
        attachScreenshot("V3_report_message")
        XCTAssertTrue(field.isHittable, "鍵盤開著時看得到輸入框")
        let typed = field.value as? String ?? ""
        XCTAssertTrue(!typed.isEmpty && typed != placeholder, "輸入的文字要出現在輸入框：\(typed)")
        // 點輸入框以外的地方收起鍵盤
        app.navigationBars["訓練報告"].staticTexts["訓練報告"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "點空白處要收起鍵盤")

        let copy = app.buttons["copyReport"].firstMatch
        app.scrollIntoView(copy, tries: 6)
        XCTAssertTrue(copy.isEnabled)
        copy.tap()
        XCTAssertTrue(app.buttons["已複製"].firstMatch.waitForExistence(timeout: 2), "複製後要有回饋")

        let share = app.buttons["shareReport"].firstMatch
        let ready = await share.waitForHittable(timeout: 5)
        XCTAssertTrue(ready && share.isEnabled)
        share.tap()
        let shown = await shareSheetAppears(in: app)
        try await Task.sleep(for: .seconds(1))
        attachScreenshot("V4_report_share")
        XCTAssertTrue(shown, "按「分享報告」要出現系統分享")
    }

    /// 沒有訓練的區間：卡片寫「這段時間沒有訓練」，兩個按鈕不能按
    func testEmptyPeriodDisablesTheButtons() async throws {
        continueAfterFailure = false
        let app = openReport(range: "2020-01-01,2020-01-05")
        XCTAssertTrue(app.staticTexts["這段時間沒有訓練"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["reportPeriod"].label, "2020/01/01～2020/01/05")
        for id in ["shareReport", "copyReport"] {
            let button = app.buttons[id].firstMatch
            app.scrollIntoView(button)
            XCTAssertTrue(button.exists && !button.isEnabled, "\(id) 不能按")
        }
        attachScreenshot("E_report")
        // 換回有訓練的區間就能按
        app.segmentedControls.buttons["4 週"].tap()
        let restored = await waitForPeriod(periodText(days: 28), in: app)
        XCTAssertTrue(restored)
        let ready = await app.buttons["shareReport"].firstMatch.waitForHittable(timeout: 5)
        XCTAssertTrue(ready && app.buttons["shareReport"].firstMatch.isEnabled && app.buttons["copyReport"].firstMatch.isEnabled)
    }

    /// 兩年的自訂區間：換區間後馬上更新（計算在背景）
    func testTwoYearsUpdatesQuickly() async throws {
        continueAfterFailure = false
        let first = calendar.date(byAdding: .day, value: -729, to: .now)!
        let c = calendar.dateComponents([.year, .month, .day], from: first), t = calendar.dateComponents([.year, .month, .day], from: .now)
        let range = String(format: "%04d-%02d-%02d,%04d-%02d-%02d", c.year!, c.month!, c.day!, t.year!, t.month!, t.day!)
        let app = openReport(range: range)
        let twoYears = periodText(days: 730)
        let opened = await waitForPeriod(twoYears, in: app)
        XCTAssertTrue(opened)
        for (title, expected) in [("4 週", periodText(days: 28)), ("自訂", twoYears), ("8 週", periodText(days: 56)), ("自訂", twoYears),
                                  ("4 週", periodText(days: 28))] {
            app.segmentedControls.buttons[title].tap()
            let updated = await waitForPeriod(expected, in: app, timeout: 3)
            XCTAssertTrue(updated, "\(title)：3 秒內要更新成 \(expected)")
        }
    }
}
