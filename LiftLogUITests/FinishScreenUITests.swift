import XCTest

/// CHANGE_20 §5：完成畫面的版面。最上面置中的「訓練完成」和訓練名稱，三張小卡（時長、動作、組），
/// 「完成」固定在最下面（往上捲時位置不變）；按「完成」關閉
@MainActor
final class FinishScreenUITests: XCTestCase {
    func testTheFinishScreenLayout() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-previewFinishSummary", "YES"])
        let title = app.staticTexts["訓練完成"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        try await Task.sleep(for: .seconds(1.5))

        let screen = app.windows.firstMatch.frame
        XCTAssertEqual(title.frame.midX, screen.midX, accuracy: 2, "「訓練完成」置中")
        let stats = app.descendants(matching: .any)["finishStats"].firstMatch
        XCTAssertTrue(stats.exists, "要有三張小卡")
        XCTAssertLessThan(title.frame.maxY, stats.frame.minY, "「訓練完成」在小卡上面")
        for word in ["時長", "動作", "組"] {
            let tile = stats.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH %@", word)).firstMatch
            XCTAssertTrue(tile.exists, "要有「\(word)」的小卡")
        }

        let done = app.buttons["finishDone"]
        XCTAssertTrue(done.exists && done.isHittable, "要有「完成」")
        XCTAssertGreaterThan(done.frame.maxY, screen.maxY - 120, "「完成」在最下面：\(done.frame)")
        attachScreenshot("V5_finish")
        let pinned = done.frame
        app.swipeUp()
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(done.frame.minY, pinned.minY, accuracy: 1, "往上捲時「完成」固定在最下面")
        attachScreenshot("V5_finish_scrolled")

        done.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5), "按「完成」關閉")
    }
}
