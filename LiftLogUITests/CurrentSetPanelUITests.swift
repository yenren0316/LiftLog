import XCTest

/// CHANGE_19 §3、CHANGE_21 §1：進行中的訓練只有「目前這組」面板，沒有每一組的表格。示範訓練是臥推（推，上一次 55 kg × 8 的灰字預填）、
/// 輔助引體向上、跑步機：臥推是目前的動作（完整的面板），其他兩個縮成一列
@MainActor
final class CurrentSetPanelUITests: XCTestCase {
    /// 沒有表格；拖重量尺、按 ＋、加次數，按「完成第 1 組」→ 第 1 組完成、記下的就是這個值，面板換成第 2 組
    func testThePanelIsTheOnlyInput() async throws {
        let app = try await startDemoWorkout()
        // S3：沒有表格（組號、上一次、kg、次、✓ 的列），其他動作縮成一列
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier ENDSWITH '-check'")).count, 0, "訓練中不該有表格的 ✓")
        XCTAssertEqual(app.textFields.matching(NSPredicate(format: "(identifier ENDSWITH '-weight' OR identifier ENDSWITH '-reps') AND NOT identifier BEGINSWITH 'panel-'")).count, 0,
                       "訓練中不該有表格的輸入框")
        XCTAssertEqual(collapsedRows(app).count, 2, "輔助引體向上和跑步機縮成一列")
        XCTAssertTrue(collapsedRow(app, "輔助引體向上").label.contains("5 組"), collapsedRow(app, "輔助引體向上").label)

        let ruler = app.descendants(matching: .any)["ruler"].firstMatch
        XCTAssertTrue(ruler.waitForExistence(timeout: 5), "目前這組有重量尺")
        XCTAssertTrue(dot(app, "第 1 組", "目前這組").exists, "目前這組是第 1 組")
        XCTAssertTrue(app.buttons["addSetDot"].exists, "圓點最後是「＋」")
        let first = dot(app, "第 1 組", "目前這組")
        let second = dot(app, "第 2 組", "還沒做")
        for button in [first, second, app.buttons["addSetDot"]] {
            XCTAssertGreaterThanOrEqual(button.frame.width, 44)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        }
        XCTAssertFalse(first.frame.intersects(second.frame))
        let previous = app.descendants(matching: .any)["previousSet"].firstMatch
        XCTAssertTrue(previous.exists && previous.label.hasPrefix("上一次 "), "要有「上一次」：\(previous.label)")
        assertNoUpNext(app)
        let before = ruler.value as? String ?? ""
        XCTAssertTrue(before.hasSuffix("公斤"), before)
        attachScreenshot("V1_workout_focus")

        // 往左拖：加重（模擬器偶爾漏掉手勢：沒變時再拖一次）
        let center = ruler.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        var dragged = before
        for _ in 0..<2 where dragged == before {
            center.press(forDuration: 0.05, thenDragTo: center.withOffset(CGVector(dx: -56, dy: 0)))
            try await Task.sleep(for: .seconds(0.8))
            dragged = ruler.value as? String ?? ""
        }
        XCTAssertNotEqual(dragged, before, "往左拖要改重量")
        XCTAssertGreaterThan(number(dragged), number(before), "往左拖是加重：\(before) → \(dragged)")

        // ＋ 一格（槓鈴 2.5 kg）、次數 ＋1
        app.buttons["加 2.5 kg"].tap()
        try await Task.sleep(for: .seconds(0.4))
        let plus = ruler.value as? String ?? ""
        XCTAssertEqual(number(plus), number(dragged) + 2.5, accuracy: 0.01, "＋ 是一格：\(dragged) → \(plus)")
        app.buttons["多一下"].tap()
        try await Task.sleep(for: .seconds(0.6))
        let reps = panelValue(app, "reps")

        let complete = app.buttons["completeCurrentSet"]
        XCTAssertTrue(complete.label.hasPrefix("完成第 1 組"), complete.label)
        complete.tap()
        allowNotificationsIfAsked()
        // CHANGE_20 §4：完成之後換成休息畫面，「看訓練內容」回到訓練畫面
        let back = app.buttons["restBack"]
        XCTAssertTrue(back.waitForExistence(timeout: 5), "完成一組之後是休息畫面")
        back.tap()
        XCTAssertTrue(dot(app, "第 2 組", "目前這組").waitForExistence(timeout: 3), "面板換成第 2 組")
        XCTAssertTrue(dot(app, "第 1 組", "已完成").exists, "第 1 組的圓點是已完成")
        // 點已完成的第 1 組：記下的是面板上的值
        dot(app, "第 1 組", "已完成").tap()
        XCTAssertTrue(app.buttons["completeCurrentSet"].label.hasPrefix("更新第 1 組"), app.buttons["completeCurrentSet"].label)
        XCTAssertEqual(number(panelValue(app, "weight")), number(plus), accuracy: 0.01, "記下來的重量是尺上的值")
        XCTAssertEqual(panelValue(app, "reps"), reps, "記下來的次數是面板上的值")
        try await finish(app)
    }

    /// 點已完成的圓點：「更新第 N 組」只改數字、不休息；「取消完成」保留數字；點還沒做的圓點「刪除這組」先確認；「＋」沿用前一組
    func testDotsUpdateUncompleteDeleteAndAdd() async throws {
        let app = try await startDemoWorkout()
        let complete = app.buttons["completeCurrentSet"]
        complete.tap()
        allowNotificationsIfAsked()
        let skip = app.buttons["跳過休息"]
        XCTAssertTrue(skip.waitForExistence(timeout: 5))
        skip.tap()
        XCTAssertTrue(dot(app, "第 1 組", "已完成").waitForExistence(timeout: 3))
        let repsBefore = number(panelValue(app, "reps"))

        // 已完成的第 1 組：次數 +1 →「更新第 1 組」→ 回到下一組，不開始休息
        dot(app, "第 1 組", "已完成").tap()
        XCTAssertTrue(complete.label.hasPrefix("更新第 1 組"), complete.label)
        XCTAssertTrue(app.staticTexts["第 1 組・已完成"].exists, "面板標題是第 1 組・已完成")
        XCTAssertTrue(app.buttons["uncompleteSet"].exists && app.buttons["deleteSet"].exists, "要有「取消完成」和「刪除這組」")
        app.buttons["多一下"].tap()
        try await Task.sleep(for: .seconds(0.4))
        let updated = number(panelValue(app, "reps"))
        attachScreenshot("V2_done_set")
        complete.tap()
        try await Task.sleep(for: .seconds(0.6))
        XCTAssertTrue(dot(app, "第 2 組", "目前這組").exists, "更新之後回到下一組（第 2 組）")
        XCTAssertFalse(app.descendants(matching: .any)["restScreen"].firstMatch.exists, "更新不開始休息")
        XCTAssertFalse(app.staticTexts["restCountdown"].exists, "更新不開始休息")
        dot(app, "第 1 組", "已完成").tap()
        XCTAssertEqual(number(panelValue(app, "reps")), updated, accuracy: 0.01, "第 1 組更新成 \(updated) 下")

        // 取消完成：第 1 組變回還沒做（也是下一組），數字保留
        app.buttons["uncompleteSet"].tap()
        XCTAssertTrue(dot(app, "第 1 組", "目前這組").waitForExistence(timeout: 3), "取消完成之後第 1 組是下一組")
        XCTAssertEqual(number(panelValue(app, "reps")), updated, accuracy: 0.01, "取消完成保留數字")
        XCTAssertNotEqual(updated, repsBefore)

        // 還沒做的第 3 組：「完成第 3 組」，刪除這組要先確認
        dot(app, "第 3 組", "還沒做").tap()
        XCTAssertTrue(complete.label.hasPrefix("完成第 3 組"), complete.label)
        app.buttons["deleteSet"].tap()
        let alert = app.alerts["刪除第 3 組？"]
        XCTAssertTrue(alert.waitForExistence(timeout: 3), "刪除前要確認")
        XCTAssertTrue(alert.buttons["取消"].exists, "確認要有取消")
        attachScreenshot("V2_delete_confirm")
        alert.buttons["刪除"].tap()
        XCTAssertTrue(dot(app, "第 3 組", "還沒做").waitForNonExistence(timeout: 3), "第 3 組刪掉了")
        XCTAssertTrue(dot(app, "第 1 組", "目前這組").exists, "刪除之後回到下一組")

        // 第 2 組少一下，按「＋」：新的第 3 組沿用第 2 組的重量和次數
        dot(app, "第 2 組", "還沒做").tap()
        app.buttons["少一下"].tap()
        try await Task.sleep(for: .seconds(0.4))
        let secondWeight = panelValue(app, "weight"), secondReps = panelValue(app, "reps")
        app.buttons["addSetDot"].tap()
        let third = dot(app, "第 3 組", "還沒做")
        XCTAssertTrue(third.waitForExistence(timeout: 3), "按「＋」多一組")
        third.tap()
        XCTAssertEqual(panelValue(app, "weight"), secondWeight, "「＋」沿用前一組的重量")
        XCTAssertEqual(panelValue(app, "reps"), secondReps, "「＋」沿用前一組的次數")
        try await finish(app)
    }

    /// 點縮起來的動作：它變成目前的動作，在原位展開（順序不變）並捲到它
    func testTappingACollapsedRowFocusesItInPlace() async throws {
        let app = try await startDemoWorkout()
        collapsedRow(app, "輔助引體向上").tap()
        let pullTitle = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '輔助引體向上'")).firstMatch
        XCTAssertTrue(pullTitle.waitForExistence(timeout: 3))
        try await Task.sleep(for: .seconds(0.8))
        XCTAssertTrue(pullTitle.isHittable, "捲到展開的動作")
        XCTAssertTrue(dot(app, "第 1 組", "目前這組").exists, "面板是輔助引體向上的第 1 組")
        XCTAssertTrue(dot(app, "第 5 組", "還沒做").exists, "輔助引體向上有 5 組")
        // 順序不變：臥推（縮起來）在上面、跑步機在下面
        let bench = collapsedRow(app, "臥推"), treadmill = collapsedRow(app, "跑步機")
        XCTAssertTrue(bench.exists && treadmill.exists, "臥推、跑步機縮成一列")
        XCTAssertLessThan(bench.frame.minY, pullTitle.frame.minY, "臥推還是在輔助引體向上的上面")
        XCTAssertLessThan(pullTitle.frame.minY, treadmill.frame.minY, "跑步機還是在輔助引體向上的下面")
        attachScreenshot("V1_focus_pull")
        assertNoUpNext(app)
        // 下一個動作就是正下方那張卡：點了展開跑步機
        for _ in 0..<4 where !treadmill.isHittable {
            app.swipeUp(velocity: .slow)
            try await Task.sleep(for: .seconds(0.4))
        }
        treadmill.tap()
        XCTAssertTrue(app.descendants(matching: .any)["panel-minutes"].firstMatch.waitForExistence(timeout: 3), "跑步機的面板是分鐘")
        XCTAssertTrue(collapsedRow(app, "輔助引體向上").exists, "輔助引體向上縮回一列")
        try await finish(app)
    }

    /// 一個動作的組都完成了：自動切到下一個還有沒完成的組的動作，和鎖定畫面的「完成這組」（下一組）同一個
    func testFinishingAnExerciseFollowsTheNextSet() async throws {
        let app = try await startDemoWorkout()
        // 先做跑步機（只有 1 組）：完成之後休息畫面的下一組、面板都回到臥推第 1 組
        collapsedRow(app, "跑步機").tap()
        XCTAssertTrue(app.descendants(matching: .any)["panel-minutes"].firstMatch.waitForExistence(timeout: 3))
        try await completeAndCheckNext(app, contains: "臥推")
        XCTAssertTrue(app.descendants(matching: .any)["panel-weight"].firstMatch.exists, "回到臥推")
        XCTAssertTrue(dot(app, "第 1 組", "目前這組").exists, "臥推第 1 組")
        // 臥推 3 組做完：切到輔助引體向上
        try await completeAndCheckNext(app, contains: "臥推")
        try await completeAndCheckNext(app, contains: "臥推")
        try await completeAndCheckNext(app, contains: "輔助引體向上")
        let pullTitle = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '輔助引體向上'")).firstMatch
        XCTAssertTrue(pullTitle.waitForExistence(timeout: 3), "臥推做完切到輔助引體向上")
        XCTAssertTrue(collapsedRow(app, "臥推").exists, "臥推縮成一列")
        XCTAssertTrue(dot(app, "第 1 組", "目前這組").exists, "輔助引體向上第 1 組")
        attachScreenshot("V1_auto_switch")
        try await finish(app)
    }

    /// 五種組（CHANGE_21 §1-3）：重量（臥推）、負重量（輔助引體向上）、輔助型（雙槓撐）、自重（反式划船）、計時（棒式）、跑步機。
    /// 每一種調一格再完成，記下的是面板上的值
    func testEveryKindOfSetUsesThePanel() async throws {
        let app = try await startDemoWorkout(names: "臥推,輔助引體向上,雙槓撐,反式划船,棒式,跑步機")
        let ruler = app.descendants(matching: .any)["ruler"].firstMatch
        let kinds: [(name: String, primary: String, plus: String, secondary: [String], shot: String)] = [
            ("臥推", "weight", "加 2.5 kg", ["reps"], "V3_kind_weight"),
            ("輔助引體向上", "weight", "加 1 kg", ["reps"], "V3_kind_negative"),
            ("雙槓撐", "weight", "加 1 kg", ["reps"], "V3_kind_assisted"),
            ("反式划船", "reps", "多一下", ["weight"], "V3_kind_bodyweight"),
            ("棒式", "seconds", "加 5 秒", ["weight"], "V3_kind_timed"),
            ("跑步機", "minutes", "加 1 分鐘", ["incline", "speed"], "V3_kind_treadmill"),
        ]
        for kind in kinds {
            if kind.name != "臥推" {
                let row = collapsedRow(app, kind.name)
                for _ in 0..<6 where !(row.exists && row.isHittable) {
                    app.swipeUp(velocity: .slow)
                    try await Task.sleep(for: .seconds(0.4))
                }
                row.tap()
            }
            let primary = app.descendants(matching: .any)["panel-\(kind.primary)"].firstMatch
            XCTAssertTrue(primary.waitForExistence(timeout: 3), "\(kind.name)：大字是 \(kind.primary)")
            try await Task.sleep(for: .seconds(0.8))
            XCTAssertTrue(ruler.exists, "\(kind.name)：要有重量尺")
            for field in kind.secondary {
                XCTAssertTrue(app.descendants(matching: .any)["panel-\(field)"].firstMatch.exists, "\(kind.name)：要有 \(field)")
            }
            let before = ruler.value as? String ?? ""
            // 模擬器偶爾漏掉點擊：沒變時再按一次
            for _ in 0..<2 where (ruler.value as? String ?? "") == before {
                app.buttons[kind.plus].firstMatch.tap()
                try await Task.sleep(for: .seconds(0.6))
            }
            let adjusted = ruler.value as? String ?? ""
            XCTAssertNotEqual(adjusted, before, "\(kind.name)：「\(kind.plus)」要改尺上的值")
            let complete = app.buttons["completeCurrentSet"]
            XCTAssertTrue(complete.label.hasPrefix("完成第 1 組"), complete.label)
            attachScreenshot(kind.shot)
            // 完成：記下的是面板上的值（點已完成的第 1 組看）
            complete.tap()
            allowNotificationsIfAsked()
            let skip = app.buttons["跳過休息"]
            if skip.waitForExistence(timeout: 5) { skip.tap() }
            try await Task.sleep(for: .seconds(0.6))
            if kind.name != "臥推" {
                // 跳過休息時面板回到下一組（CHANGE_21 §4：依順序第一個沒打勾的組，就是休息畫面寫的臥推第 2 組）
                XCTAssertTrue(app.staticTexts["panelTitle"].waitForExistence(timeout: 3))
                XCTAssertTrue(complete.label.hasPrefix("完成第 2 組"), "\(kind.name)：跳過休息後面板是下一組（臥推第 2 組）：\(complete.label)")
                // 捲到這個動作（清單是 lazy 的，捲到之前這一列不存在）、點它展開回來
                let row = collapsedRow(app, kind.name)
                for _ in 0..<8 where !(row.exists && row.isHittable) {
                    app.swipeUp(velocity: .slow)
                    try await Task.sleep(for: .seconds(0.4))
                }
                row.tap()
                XCTAssertTrue(row.waitForNonExistence(timeout: 3), "\(kind.name)：點了要展開")
                try await Task.sleep(for: .seconds(0.4))
                if kind.name == "跑步機" {
                    // 只有一組：面板是「這個動作完成了」
                    let title = app.staticTexts["panelTitle"]
                    XCTAssertEqual(title.label, "這個動作完成了")
                }
            }
            let done = dot(app, "第 1 組", "已完成")
            XCTAssertTrue(done.waitForExistence(timeout: 3), "\(kind.name)：第 1 組完成")
            done.tap()
            try await Task.sleep(for: .seconds(0.4))
            XCTAssertEqual(panelValue(app, kind.primary), adjusted, "\(kind.name)：記下的是面板上的值")
            XCTAssertTrue(complete.label.hasPrefix("更新第 1 組"), complete.label)
        }
        try await finish(app)
    }

    /// CHANGE_24 §2：動作卡片是共用的卡片（一整列），行為和以前一樣——點卡片的空白處沒有反應（不會打開 ⋯ 選單），
    /// ⋯ 選單打得開；從重量尺上開始往上滑是捲動清單，重量不變
    func testCardBlankAreaMenuAndScrollingFromTheRuler() async throws {
        let app = try await startDemoWorkout()
        let menuItem = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '每格重量'")).firstMatch
        let menu = app.buttons["動作選單"].firstMatch
        let title = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '臥推'")).firstMatch
        // 標題和 ⋯ 之間、卡片左邊的留白（卡片的內距裡）
        let panel = app.descendants(matching: .any)["currentSetPanel"].firstMatch
        for blank in [app.point(x: (title.frame.maxX + menu.frame.minX) / 2, y: title.frame.midY),
                      app.point(x: panel.frame.minX - 8, y: panel.frame.midY)] {
            blank.tap()
            try await Task.sleep(for: .seconds(0.8))
            XCTAssertFalse(menuItem.exists, "點卡片的空白處不該打開 ⋯ 選單")
            XCTAssertTrue(dot(app, "第 1 組", "目前這組").exists, "點卡片的空白處面板不變")
        }
        menu.tap()
        XCTAssertTrue(menuItem.waitForExistence(timeout: 3), "⋯ 選單打得開")
        XCTAssertTrue(app.buttons["換動作"].exists && app.buttons["移除"].exists)
        app.point(x: 60, y: app.frame.height - 60).tap()
        XCTAssertTrue(menuItem.waitForNonExistence(timeout: 3), "點旁邊關掉選單")
        try await Task.sleep(for: .seconds(0.6))

        // 從重量尺上開始往上滑
        let ruler = app.descendants(matching: .any)["ruler"].firstMatch
        let value = ruler.value as? String ?? "", top = ruler.frame.minY
        var moved = false
        for _ in 0..<2 where !moved {
            let center = ruler.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            center.press(forDuration: 0.05, thenDragTo: center.withOffset(CGVector(dx: 0, dy: -200)), withVelocity: .slow,
                         thenHoldForDuration: 0.2)
            try await Task.sleep(for: .seconds(0.8))
            moved = ruler.frame.minY < top - 60
        }
        XCTAssertTrue(moved, "從重量尺往上滑要捲動清單：\(top) → \(ruler.frame.minY)")
        XCTAssertEqual(ruler.value as? String, value, "往上滑不改重量")
        try await finish(app)
    }

    // MARK: - 共用

    /// CHANGE_24 §2：面板下面沒有「接下來」，下一個動作就是正下方那張卡
    private func assertNoUpNext(_ app: XCUIApplication) {
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '接下來'")).firstMatch.exists,
                       "訓練畫面不該有「接下來」")
    }

    private func startDemoWorkout(names: String? = nil) async throws -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-demoWorkout", "YES"] + (names.map { ["-demoWorkoutNames", $0] } ?? []))
        XCTAssertTrue(app.buttons["縮小"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["completeCurrentSet"].waitForExistence(timeout: 5))
        try await Task.sleep(for: .seconds(1.5))
        return app
    }

    /// 完成目前這組：休息畫面的下一組要是 contains 那個動作，按「跳過休息」回到訓練內容
    private func completeAndCheckNext(_ app: XCUIApplication, contains name: String) async throws {
        app.buttons["completeCurrentSet"].tap()
        allowNotificationsIfAsked()
        let next = app.descendants(matching: .any)["restNextSet"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5), "完成之後是休息畫面")
        XCTAssertTrue(next.label.contains(name), "休息畫面的下一組是\(name)：\(next.label)")
        app.buttons["跳過休息"].tap()
        XCTAssertTrue(next.waitForNonExistence(timeout: 3))
        try await Task.sleep(for: .seconds(0.6))
    }

    private func finish(_ app: XCUIApplication) async throws {
        app.terminate()
        app.launchArguments = ["-discardActive", "YES"]
        app.launch()
        try await Task.sleep(for: .seconds(3))
    }

    private func collapsedRows(_ app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: "collapsedExercise")
    }

    private func collapsedRow(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        collapsedRows(app).matching(NSPredicate(format: "label BEGINSWITH %@", "\(name)，")).firstMatch
    }

    /// 進度圓點的一顆（label「第 1 組」、value「已完成／目前這組／還沒做」）
    private func dot(_ app: XCUIApplication, _ label: String, _ value: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value == %@", label, value)).firstMatch
    }

    /// 面板上那一欄念出來的值（「57.5 公斤」「9 下」）
    private func panelValue(_ app: XCUIApplication, _ field: String) -> String {
        app.descendants(matching: .any)["panel-\(field)"].firstMatch.value as? String ?? ""
    }

    /// 「57.5 公斤」「9 下」→ 57.5、9
    private func number(_ text: String) -> Double {
        Double(text.split(separator: " ").first.map(String.init)?.replacingOccurrences(of: "−", with: "-") ?? "") ?? .nan
    }
}
