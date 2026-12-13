import XCTest

/// CHANGE_21 §5-3：拖動重量尺。來回慢慢拖 6 次（每次約 140 pt、0.7 秒），每次都要改到重量。
/// 啟動參數 -measureDial YES：App 量拖動時主執行緒每一輪忙多久（CFRunLoop 的 observer，超過一個畫面 16.7 ms 算掉格）和每一格的處理（os_signpost），
/// 結果寫進系統紀錄（category hitch），
/// 修改前後的數字在 CHANGE_21 報告第 5-3 節
@MainActor
final class DialDragUITests: XCTestCase {
    func testDraggingTheRulerBackAndForth() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-demoWorkout", "YES", "-measureDial", "YES"])
        XCTAssertTrue(app.buttons["縮小"].waitForExistence(timeout: 15))
        // App 先量 2 秒不動時的畫面間隔（對照組）
        try await Task.sleep(for: .seconds(4))
        let dial = app.descendants(matching: .any)["ruler"].firstMatch
        XCTAssertTrue(dial.waitForExistence(timeout: 5), "目前這組要有重量尺")
        var changes = 0
        for index in 0..<6 {
            let before = dial.value as? String ?? ""
            let center = dial.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            // 往左拖加重、往右拖減重；先往左，回到原本附近
            let dx: CGFloat = index.isMultiple(of: 2) ? -140 : 140
            center.press(forDuration: 0.05, thenDragTo: center.withOffset(CGVector(dx: dx, dy: 0)),
                         withVelocity: XCUIGestureVelocity(200), thenHoldForDuration: 0.3)
            // 放開後 1 秒內的處理也量（存檔後的重算），等它量完再拖下一次
            try await Task.sleep(for: .seconds(2))
            if (dial.value as? String ?? "") != before { changes += 1 }
        }
        // 模擬器偶爾漏掉手勢：6 次裡至少 5 次改到重量
        XCTAssertGreaterThanOrEqual(changes, 5, "拖動重量尺要改到重量")
        attachScreenshot("dial_after_drags")

        app.terminate()
        app.launchArguments = ["-discardActive", "YES"]
        app.launch()
        try await Task.sleep(for: .seconds(3))
    }
}
