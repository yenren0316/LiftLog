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

    /// 訓練中填重量：點空白處、往下拖都能收起；沒有鍵盤列（CHANGE_11 §4-2 換成候選列）
    func testWorkoutFieldsDismiss() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-demoWorkout", "YES"])
        XCTAssertTrue(app.buttons["縮小"].waitForExistence(timeout: 15))
        try await Task.sleep(for: .seconds(1.5))
        // 組的重量欄（窄的那幾格；最上面的訓練名稱也是輸入框）
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5))
        let field = app.textFields.allElementsBoundByIndex.first { $0.frame.width < 120 && $0.isHittable } ?? app.textFields.firstMatch
        let fields = app.textFields.allElementsBoundByIndex.prefix(4).map { "\($0.frame) \($0.isHittable)" }
        attachScreenshot("workout_before_tap")
        var shown = false
        for _ in 0..<2 where !shown {
            field.tap()
            shown = await waitForKeyboard(true, timeout: 5)
        }
        XCTAssertTrue(shown, "點重量欄要打開鍵盤：\(fields)")
        try await Task.sleep(for: .seconds(0.8))
        attachScreenshot("workout_keyboard")
        // CHANGE_11 §4-2：鍵盤列（-2.5／+2.5／+5、下一格、完成）換成候選列
        XCTAssertFalse(app.buttons["下一格"].exists, "不該再有鍵盤列的「下一格」")
        XCTAssertFalse(app.buttons["+2.5"].exists, "不該再有鍵盤列的 +2.5")
        // 點輸入框以外的文字：表格上面的欄名「上一次」。CHANGE_20 §3 起「目前這組」變高，打開鍵盤時
        // 標題下面的日期（CHANGE_11～19 點的地方）捲到畫面外
        var hiddenByTap = false
        for _ in 0..<2 where !hiddenByTap {
            let header = app.nearestText(above: field, matching: NSPredicate(format: "label == '上一次'"))
            XCTAssertNotNil(header, "重量欄上面要有欄名「上一次」")
            header?.tap()
            hiddenByTap = await waitForKeyboard(false, timeout: 4)
        }
        XCTAssertTrue(hiddenByTap, "點輸入框以外的地方要收起鍵盤")
        // 再打開，往下拖到鍵盤裡收起
        var shownAgain = false
        for _ in 0..<2 where !shownAgain {
            field.tap()
            shownAgain = await waitForKeyboard(true, timeout: 5)
        }
        XCTAssertTrue(shownAgain)
        let start = app.point(x: app.frame.midX, y: app.frame.height * 0.35)
        start.press(forDuration: 0.05, thenDragTo: app.point(x: app.frame.midX, y: app.frame.height * 0.95),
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
    /// 組與組之間、說明列、動作標題
    func testWorkoutBlankAreasDismiss() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        // 臥推當 DE 主項：kg 欄灰字預填建議重量
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-demoWorkout", "YES", "-demoWorkoutRoles", "dynamicEffort,pull,cardio"])
        XCTAssertTrue(app.buttons["縮小"].waitForExistence(timeout: 15))
        try await Task.sleep(for: .seconds(1.5))
        let first = app.textFields["臥推-1-weight"].firstMatch
        let second = app.textFields["臥推-2-weight"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5) && second.exists)
        func openKeyboard(_ field: XCUIElement) async -> Bool {
            for _ in 0..<2 {
                field.tap()
                if await waitForKeyboard(true, timeout: 4) { return true }
            }
            return false
        }
        func tapAndExpectHidden(_ name: String, opening field: XCUIElement? = nil, _ tap: () -> Void) async {
            let opened = await openKeyboard(field ?? first)
            XCTAssertTrue(opened, "\(name)：要先打開鍵盤")
            try? await Task.sleep(for: .seconds(0.6))
            tap()
            let hidden = await waitForKeyboard(false, timeout: 4)
            if !hidden { attachScreenshot("blank_\(name)") }
            XCTAssertTrue(hidden, "點\(name)要收起鍵盤")
        }
        // V4：kg 欄、次數欄的鍵盤上方沒有鍵盤列（iOS 26 會畫成浮在鍵盤上方的膠囊），也沒有候選列（§4-2 拿掉）
        for (id, name) in [("臥推-1-weight", "kg"), ("臥推-1-reps", "reps")] {
            var shown = false
            for _ in 0..<2 where !shown {
                app.textFields[id].firstMatch.tap()
                shown = await waitForKeyboard(true, timeout: 4)
            }
            XCTAssertTrue(shown, "\(name)：要打開鍵盤")
            try await Task.sleep(for: .seconds(0.8))
            attachScreenshot("V4_\(name)_keyboard")
            XCTAssertFalse(app.buttons["下一格"].exists || app.buttons["+2.5"].exists, "\(name)：不該有鍵盤列")
            XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'candidate-'")).firstMatch.exists,
                           "\(name)：不該有候選列")
        }
        // 組與組之間：第 1 組和第 2 組中間的空隙，靠左（組號的左邊）。
        // CHANGE_19 §3 起表格上面有「目前這組」，打開第 1 組的鍵盤時第 2 組在鍵盤後面：打開第 2 組的，兩列都在鍵盤上方
        await tapAndExpectHidden("組與組之間", opening: second) {
            app.point(x: 8, y: (first.frame.maxY + second.frame.minY) / 2).tap()
        }
        // 動作標題（點了也會打開動作說明，關掉它）。CHANGE_19 §3 起臥推的標題和組之間隔著「目前這組」，
        // 鍵盤打開時標題在畫面外：改用下一張卡片（輔助引體向上，標題就在組的上面），先捲到它
        let pullField = app.textFields["輔助引體向上-1-weight"].firstMatch
        for _ in 0..<8 where !(pullField.exists && pullField.isHittable) {
            app.swipeUp(velocity: .slow)
            try await Task.sleep(for: .seconds(0.5))
        }
        XCTAssertTrue(pullField.isHittable, "要捲到輔助引體向上的組")
        // 說明列（預設參數「…・休息 60–90 秒」）：CHANGE_20 §3 起臥推的說明列在鍵盤打開時捲到畫面外，
        // 改用輔助引體向上的說明列
        await tapAndExpectHidden("說明列", opening: pullField) {
            let line = app.nearestText(above: pullField, matching: NSPredicate(format: "label CONTAINS '休息'"))
            XCTAssertNotNil(line, "輔助引體向上要有說明列")
            line?.tap()
        }
        await tapAndExpectHidden("動作標題", opening: pullField) {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH '輔助引體向上'")).firstMatch.tap()
        }
        try await Task.sleep(for: .seconds(1))
        if !app.buttons["縮小"].isHittable { app.swipeDown(velocity: .fast) }
        // 收掉示範訓練
        app.terminate()
        app.launchArguments = ["-discardActive", "YES"]
        app.launch()
        try await Task.sleep(for: .seconds(3))
    }
}
