import XCTest
// 每個 Swift target 建置時都會跑 App Intents 的 metadata 擷取，target 沒有連結 AppIntents 時會印一行警告；
// UI 測試本身用不到，連結它只是為了建置沒有警告（CHANGE_10 G1）
import AppIntents

extension XCTestCase {
    /// 截圖存進測試結果（xcresulttool export attachments 取出），名稱用來辨識
    @MainActor
    func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// 休息倒數第一次排通知時，系統會問通知權限（對話框在 SpringBoard，會擋住 App 的點擊）：按「允許」
    @MainActor
    func allowNotificationsIfAsked(timeout: TimeInterval = 3) {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        guard alert.waitForExistence(timeout: timeout) else { return }
        let allow = alert.buttons["允許"]
        (allow.exists ? allow : alert.buttons.element(boundBy: alert.buttons.count - 1)).tap()
    }
}

extension XCUIElement {
    /// 在 timeout 內等到 isHittable 變成 expected（分頁列收起和出現有動畫）
    @MainActor
    func waitForHittable(_ expected: Bool = true, timeout: TimeInterval = 3) async -> Bool {
        let deadline = Date.now.addingTimeInterval(timeout)
        while Date.now < deadline {
            if (exists && isHittable) == expected { return true }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return (exists && isHittable) == expected
    }
}

extension XCUIApplication {
    /// 先用 -discardActive 收掉上一次留下的進行中訓練（失敗的測試可能沒收），再用 arguments 啟動
    func launchWithoutActiveWorkout(_ arguments: [String]) {
        launchArguments = ["-discardActive", "YES"]
        launch()
        _ = wait(for: .runningForeground, timeout: 10)
        Thread.sleep(forTimeInterval: 2)
        terminate()
        launchArguments = arguments
        launch()
    }

    /// 畫面上的座標（左上角為原點）
    func point(x: CGFloat, y: CGFloat) -> XCUICoordinate {
        coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
    }

    /// 訓練畫面的表格在「目前這組」下面（CHANGE_20 §3），休息時上面還有倒數：把那一列慢慢往上捲進畫面。
    /// 從左邊的留白開始拖（不碰到重量轉盤），每次約 1/4 個畫面，最多 tries 次
    func scrollIntoView(_ element: XCUIElement, tries: Int = 4) {
        for _ in 0..<tries where !(element.exists && element.isHittable) {
            point(x: 12, y: frame.height * 0.7)
                .press(forDuration: 0.05, thenDragTo: point(x: 12, y: frame.height * 0.45), withVelocity: .slow,
                       thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 0.5)
        }
    }

    /// 在 field 上面、離它最近而且點得到的文字（點空白處收起鍵盤的測試用）
    func nearestText(above field: XCUIElement, matching predicate: NSPredicate) -> XCUIElement? {
        staticTexts.matching(predicate).allElementsBoundByIndex
            .filter { $0.isHittable && $0.frame.maxY <= field.frame.minY }
            .max { $0.frame.maxY < $1.frame.maxY }
    }
}
