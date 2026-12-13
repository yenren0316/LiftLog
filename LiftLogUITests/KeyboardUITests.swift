import XCTest

/// CHANGE_10 §1：鍵盤上方不再有 CHANGE_08 的「完成」；點輸入框以外的地方、往下捲都能收起鍵盤
@MainActor
final class KeyboardUITests: XCTestCase {
    private var keyboardShown: Bool { XCUIApplication().keyboards.firstMatch.exists }

    private func waitForKeyboard(_ shown: Bool, timeout: TimeInterval = 3) async -> Bool {
        let deadline = Date.now.addingTimeInterval(timeout)
        while Date.now < deadline {
            if keyboardShown == shown { return true }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return keyboardShown == shown
    }

    /// 記錄體重（不能捲動的 sheet）：數字鍵盤上方沒有「完成」，點空白處收起
    func testWeightSheetDismissesOnTapOutside() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-startTab", "1", "-historySegment", "stats",
                                         "-openWeightEntry", "YES", "-focusWeight", "YES"])
        let opened = app.navigationBars["記錄體重"].waitForExistence(timeout: 15)
        if !opened { attachScreenshot("weight_sheet_missing") }
        XCTAssertTrue(opened, "要打開記錄體重")
        let shown = await waitForKeyboard(true, timeout: 5)
        XCTAssertTrue(shown, "要自動打開數字鍵盤")
        try await Task.sleep(for: .seconds(0.8))
        attachScreenshot("weight_keyboard")
        XCTAssertFalse(app.toolbars.buttons["完成"].exists, "鍵盤上方不該有「完成」")
        XCTAssertFalse(app.buttons["完成"].exists, "畫面上不該有「完成」")
        // 點標題列（不是輸入框）；模擬器忙的時候第一下可能沒被收到，最多點兩次
        var hidden = false
        for _ in 0..<2 where !hidden {
            app.navigationBars["記錄體重"].staticTexts["記錄體重"].tap()
            hidden = await waitForKeyboard(false, timeout: 4)
        }
        XCTAssertTrue(hidden, "點輸入框以外的地方要收起鍵盤")
        // 點輸入框又會打開
        app.textFields.firstMatch.tap()
        let again = await waitForKeyboard(true, timeout: 5)
        XCTAssertTrue(again)
    }

    /// 訓練中直接輸入面板的數字（CHANGE_21 §5-2；CHANGE_21 §1 起訓練中沒有表格）：點空白處、往下拖都能收起；
    /// 沒有鍵盤列（CHANGE_11 §4-2）、也沒有候選列
    func testWorkoutFieldsDismiss() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-demoWorkout", "YES"])
        XCTAssertTrue(app.buttons["縮小"].waitForExistence(timeout: 15))
        try await Task.sleep(for: .seconds(1.5))
        let weight = app.textFields["panel-weight"], reps = app.textFields["panel-reps"]
        XCTAssertTrue(weight.waitForExistence(timeout: 5) && reps.exists)
        for (field, name) in [(weight, "kg"), (reps, "reps")] {
            let shown = await openKeyboard(field)
            XCTAssertTrue(shown, "\(name)：點數字要打開鍵盤")
            try await Task.sleep(for: .seconds(0.8))
            attachScreenshot("V4_\(name)_keyboard")
            XCTAssertFalse(app.buttons["下一格"].exists || app.buttons["+2.5"].exists, "\(name)：不該有鍵盤列")
            XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'candidate-'")).firstMatch.exists,
                           "\(name)：不該有候選列")
        }
        // 點輸入框以外的文字：面板的標題「目前這組」
        var hiddenByTap = false
        for _ in 0..<2 where !hiddenByTap {
            app.staticTexts["panelTitle"].tap()
            hiddenByTap = await waitForKeyboard(false, timeout: 4)
        }
        XCTAssertTrue(hiddenByTap, "點輸入框以外的地方要收起鍵盤")
        // 再打開，往下拖到鍵盤裡收起
        let shownAgain = await openKeyboard(weight)
        XCTAssertTrue(shownAgain)
        let start = app.point(x: 12, y: app.frame.height * 0.35)
        start.press(forDuration: 0.05, thenDragTo: app.point(x: 12, y: app.frame.height * 0.95),
                    withVelocity: .default, thenHoldForDuration: 0.1)
        let hiddenByScroll = await waitForKeyboard(false)
        XCTAssertTrue(hiddenByScroll, "往下捲要收起鍵盤")
        // 收掉示範訓練
        app.terminate()
        app.launchArguments = ["-discardActive", "YES"]
        app.launch()
        try await Task.sleep(for: .seconds(3))
    }

    /// CHANGE_11 §4-1：訓練畫面右上角的「完成」是結束訓練，所以點空白處都要能收起鍵盤：
    /// 說明列、「上一次」、面板的空白處、動作標題
    func testWorkoutBlankAreasDismiss() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-demoWorkout", "YES", "-demoWorkoutRoles", "dynamicEffort,pull,cardio"])
        XCTAssertTrue(app.buttons["縮小"].waitForExistence(timeout: 15))
        try await Task.sleep(for: .seconds(1.5))
        let reps = app.textFields["panel-reps"]
        XCTAssertTrue(reps.waitForExistence(timeout: 5))
        func tapAndExpectHidden(_ name: String, _ tap: () -> Void) async {
            let opened = await openKeyboard(reps)
            XCTAssertTrue(opened, "\(name)：要先打開鍵盤")
            try? await Task.sleep(for: .seconds(0.6))
            tap()
            let hidden = await waitForKeyboard(false, timeout: 4)
            if !hidden { attachScreenshot("blank_\(name)") }
            XCTAssertTrue(hidden, "點\(name)要收起鍵盤")
        }
        await tapAndExpectHidden("上一次") {
            app.descendants(matching: .any)["previousSet"].firstMatch.tap()
        }
        await tapAndExpectHidden("面板的空白處") {
            let panel = app.descendants(matching: .any)["currentSetPanel"].firstMatch
            app.point(x: panel.frame.minX + 6, y: reps.frame.midY).tap()
        }
        await tapAndExpectHidden("說明列") {
            let line = app.nearestText(above: reps, matching: NSPredicate(format: "label CONTAINS '休息'"))
            XCTAssertNotNil(line, "臥推要有說明列")
            line?.tap()
        }
        await tapAndExpectHidden("動作標題") {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH '臥推'")).firstMatch.tap()
        }
        try await Task.sleep(for: .seconds(1))
        if !app.buttons["縮小"].isHittable { app.swipeDown(velocity: .fast) }
        // 收掉示範訓練
        app.terminate()
        app.launchArguments = ["-discardActive", "YES"]
        app.launch()
        try await Task.sleep(for: .seconds(3))
    }

    private func openKeyboard(_ field: XCUIElement) async -> Bool {
        for _ in 0..<2 {
            field.tap()
            if await waitForKeyboard(true, timeout: 4) { return true }
        }
        return false
    }
}
