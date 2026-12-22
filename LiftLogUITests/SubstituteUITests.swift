import XCTest

/// CHANGE_22：器材被占用時的替代。建立菜單的主項選單分兩段（V1）；選了替代開始訓練，日型和主項的角色照舊（V2）；
/// 核心的選單列出全部候選（V3）；訓練中換動作一樣有替代那一段（V4）
@MainActor
final class SubstituteUITests: XCTestCase {
    private let rotation = ["臥推", "借力推舉", "爆發划船"]
    private let substitutes = ["爆發伏地挺身", "單手壺鈴借力推舉", "單手地雷管借力推舉", "地雷管爆發划船"]

    func testStartingWithASubstituteAndReplacingItDuringTheWorkout() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-openURL", "liftlog://new", "-planAnswers", "deUpper,2,0"])
        let slot = app.buttons["planSlot-0"].firstMatch
        XCTAssertTrue(slot.waitForExistence(timeout: 15))
        try await Task.sleep(for: .seconds(1))
        XCTAssertTrue(slot.label.hasPrefix("DE 主項"), slot.label)

        // V1：兩段，共 7 個
        slot.tap()
        XCTAssertTrue(app.staticTexts["器材被占用時的替代"].firstMatch.waitForExistence(timeout: 5), "主項的選單要有替代那一段")
        XCTAssertTrue(app.staticTexts["輪替建議"].firstMatch.exists)
        try await Task.sleep(for: .seconds(0.8))
        attachScreenshot("V1_main_menu_sections")
        for name in rotation + substitutes {
            XCTAssertTrue(app.collectionViews.buttons[name].firstMatch.exists, "選單裡要有「\(name)」")
        }
        XCTAssertEqual(app.collectionViews.buttons.count, 7, "輪替 3 個、替代 4 個")

        // V2：選替代，那一格還是 DE 主項；開始後日型是 DE 上肢
        app.collectionViews.buttons["單手壺鈴借力推舉"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["器材被占用時的替代"].firstMatch.waitForNonExistence(timeout: 3))
        try await Task.sleep(for: .seconds(1))
        XCTAssertTrue(slot.label.hasPrefix("DE 主項") && slot.label.contains("單手壺鈴借力推舉"), slot.label)
        attachScreenshot("V2_plan_with_substitute")
        app.buttons["planStart"].firstMatch.tap()
        XCTAssertTrue(app.buttons["縮小"].firstMatch.waitForExistence(timeout: 10), "打開訓練畫面")
        try await Task.sleep(for: .seconds(1))
        XCTAssertTrue(text(app, containing: "單手壺鈴借力推舉").exists, "訓練的主項是選的替代")
        XCTAssertTrue(text(app, containing: "DE 主項").exists, "角色是 DE 主項")
        XCTAssertTrue(text(app, containing: "DE 上肢").exists, "日型是 DE 上肢")
        attachScreenshot("V2_workout_with_substitute")

        // V4：訓練中換動作，替代那一段列出其他替代，選了就換
        app.buttons["動作選單"].firstMatch.tap()
        let replace = app.buttons["換動作"].firstMatch
        XCTAssertTrue(replace.waitForExistence(timeout: 3))
        try await Task.sleep(for: .seconds(0.6))
        replace.tap()
        XCTAssertTrue(app.navigationBars["換動作"].waitForExistence(timeout: 5))
        let other = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '爆發伏地挺身'")).firstMatch
        let header = app.staticTexts["器材被占用時的替代"].firstMatch
        for _ in 0..<3 where !(header.exists && other.exists && other.isHittable) {
            app.swipeUp(velocity: .slow)
            try await Task.sleep(for: .seconds(0.6))
        }
        XCTAssertTrue(header.exists, "換動作要有替代那一段")
        XCTAssertTrue(other.exists, "替代裡要有「爆發伏地挺身」")
        attachScreenshot("V4_replace_sheet")
        other.tap()
        XCTAssertTrue(app.navigationBars["換動作"].waitForNonExistence(timeout: 5))
        try await Task.sleep(for: .seconds(1))
        XCTAssertTrue(text(app, containing: "爆發伏地挺身").exists, "主項換成爆發伏地挺身")
        XCTAssertFalse(text(app, containing: "單手壺鈴借力推舉").exists)
        XCTAssertTrue(text(app, containing: "DE 主項").exists, "換了還是 DE 主項")
        attachScreenshot("V4_after_replace")
        try await discard(app)
    }

    func testCoreMenuListsEveryCandidate() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-openURL", "liftlog://new", "-planAnswers", "deUpper,3,0"])
        let slot = app.buttons["planSlot-2"].firstMatch
        XCTAssertTrue(slot.waitForExistence(timeout: 15))
        try await Task.sleep(for: .seconds(1))
        XCTAssertTrue(slot.label.hasPrefix("核心"), slot.label)
        slot.tap()
        let items = app.collectionViews.buttons
        XCTAssertTrue(items.firstMatch.waitForExistence(timeout: 5))
        try await Task.sleep(for: .seconds(0.8))
        attachScreenshot("V3_core_menu")
        // 選單放不下時要捲動才會建立後面的項目：邊捲邊收集名稱
        var names = Set(items.allElementsBoundByIndex.map(\.label))
        for _ in 0..<3 where names.count < 10 {
            app.collectionViews.firstMatch.swipeUp(velocity: .slow)
            try await Task.sleep(for: .seconds(0.6))
            names.formUnion(items.allElementsBoundByIndex.map(\.label))
        }
        XCTAssertEqual(names.count, 10, "核心的 10 個候選全部列出：\(names.sorted())")
        XCTAssertFalse(app.staticTexts["器材被占用時的替代"].exists, "核心沒有替代那一段")
        try await discard(app)
    }

    private func text(_ app: XCUIApplication, containing value: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", value)).firstMatch
    }

    private func discard(_ app: XCUIApplication) async throws {
        app.terminate()
        app.launchArguments = ["-discardActive", "YES"]
        app.launch()
        try await Task.sleep(for: .seconds(3))
    }
}
