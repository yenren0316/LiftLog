import XCTest

/// CHANGE_21 §5：每格重量（動作卡片 ⋯ 選單）和直接輸入。
/// 每格重量用其他 UI 測試沒用到的前蹲舉（槓鈴，預設 2.5 kg），最後改回 2.5 kg（和設定頁一樣，存回「跟著設定」）
@MainActor
final class WeightStepUITests: XCTestCase {
    /// ⋯ →「每格重量」→ 1 kg：重量尺和 −／＋ 一格變成 1 kg
    func testWeightStepFromTheCardMenu() async throws {
        let app = try await start(names: "前蹲舉,跑步機")
        // 上一次失敗留下的設定：先改回 2.5 kg
        if !app.buttons["加 2.5 kg"].exists { try await choose(app, step: "2.5 kg", screenshot: nil) }
        XCTAssertTrue(app.buttons["加 2.5 kg"].waitForExistence(timeout: 3), "槓鈴預設每格 2.5 kg")

        try await choose(app, step: "1 kg", screenshot: "V7_weight_step_menu")
        let plus = app.buttons["加 1 kg"]
        XCTAssertTrue(plus.waitForExistence(timeout: 3), "每格 1 kg：＋ 一次 1 kg")
        XCTAssertTrue(app.buttons["減 1 kg"].exists)
        let ruler = app.descendants(matching: .any)["ruler"].firstMatch
        let before = number(ruler.value as? String ?? "")
        for _ in 0..<2 where number(ruler.value as? String ?? "") == before {
            plus.tap()
            try await Task.sleep(for: .seconds(0.6))
        }
        XCTAssertEqual(number(ruler.value as? String ?? ""), before + 1, accuracy: 0.01, "＋ 一格是 1 kg")
        try await Task.sleep(for: .seconds(0.6))
        attachScreenshot("V7_ruler_1kg")

        // 改回 2.5 kg
        try await choose(app, step: "2.5 kg", screenshot: nil)
        XCTAssertTrue(app.buttons["加 2.5 kg"].waitForExistence(timeout: 3))
        try await finish(app)
    }

    /// 直接輸入不在刻度上的 31.8：原樣記錄；之後按 ＋ 才對齊格子（32.5）
    func testDirectInputKeepsAnOffGridValue() async throws {
        let app = try await start(names: nil)
        let weight = app.textFields["panel-weight"]
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        weight.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4), "點大字打開數字鍵盤")
        weight.typeText("31.8")
        app.staticTexts["panelTitle"].tap()
        try await Task.sleep(for: .seconds(0.6))
        XCTAssertEqual(weight.value as? String, "31.8 公斤", "輸入的值原樣保留")
        let complete = app.buttons["completeCurrentSet"]
        XCTAssertTrue(complete.label.contains("31.8 kg"), complete.label)
        attachScreenshot("direct_input_31.8")
        complete.tap()
        allowNotificationsIfAsked()
        let skip = app.buttons["跳過休息"]
        if skip.waitForExistence(timeout: 5) { skip.tap() }
        let done = dot(app, "第 1 組", "已完成")
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        done.tap()
        XCTAssertEqual(app.textFields["panel-weight"].value as? String, "31.8 公斤", "記下來的是 31.8")
        // 下一組輸入 31.8 再按 ＋：往上對齊到 32.5
        dot(app, "第 2 組", "還沒做").tap()
        weight.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4))
        weight.typeText("31.8")
        app.staticTexts["panelTitle"].tap()
        try await Task.sleep(for: .seconds(0.6))
        app.buttons["加 2.5 kg"].tap()
        try await Task.sleep(for: .seconds(0.6))
        XCTAssertEqual(app.textFields["panel-weight"].value as? String, "32.5 公斤", "31.8 按 ＋ 是 32.5")
        try await finish(app)
    }

    // MARK: - 共用

    private func start(names: String?) async throws -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-demoWorkout", "YES"] + (names.map { ["-demoWorkoutNames", $0] } ?? []))
        XCTAssertTrue(app.buttons["縮小"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["completeCurrentSet"].waitForExistence(timeout: 5))
        try await Task.sleep(for: .seconds(1.5))
        return app
    }

    /// 動作卡片的 ⋯ →「每格重量」→ step
    private func choose(_ app: XCUIApplication, step: String, screenshot: String?) async throws {
        let menu = app.buttons["動作選單"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 3), "動作卡片的 ⋯")
        menu.tap()
        let item = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '每格重量'")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 3), "⋯ 選單要有「每格重量」")
        item.tap()
        let option = app.buttons[step].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 3), "每格重量的選項 \(step)")
        try await Task.sleep(for: .seconds(0.6))
        if let screenshot { attachScreenshot(screenshot) }
        option.tap()
        try await Task.sleep(for: .seconds(0.8))
    }

    private func finish(_ app: XCUIApplication) async throws {
        app.terminate()
        app.launchArguments = ["-discardActive", "YES"]
        app.launch()
        try await Task.sleep(for: .seconds(3))
    }

    private func dot(_ app: XCUIApplication, _ label: String, _ value: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value == %@", label, value)).firstMatch
    }

    /// 「57.5 公斤」→ 57.5
    private func number(_ text: String) -> Double {
        Double(text.split(separator: " ").first.map(String.init) ?? "") ?? .nan
    }
}
