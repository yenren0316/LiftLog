import XCTest
import UIKit

/// CHANGE_24 §3：設定從「今天」的齒輪、新增動作從「動作庫」的＋放大展開。關閉之後（按鈕、往下拖、換過主題）
/// 按鈕要還在而且看得到：轉場時系統會把來源的按鈕藏起來，只看 isHittable 看不出它沒有回來，所以也量截圖裡按鈕的圖示。
/// 系統的「減少動態效果」打開時整個檔案再跑一次（模擬器的系統設定，不是啟動參數）
@MainActor
final class SheetZoomUITests: XCTestCase {
    /// 齒輪 → 設定：按關閉、往下拖關閉，每次齒輪都還在，可以再打開
    func testTheGearStaysAfterClosingSettings() async throws {
        let app = launch(["-startTab", "0"])
        let gear = app.navigationBars["今天"].buttons["設定"].firstMatch
        let settings = app.navigationBars["設定"]
        XCTAssertTrue(gear.waitForExistence(timeout: 15))
        try await assertVisible(gear, "一開始的齒輪")
        for drags in [false, true, false, true] {
            gear.tap()
            XCTAssertTrue(settings.waitForExistence(timeout: 5), "點齒輪打開設定")
            try await Task.sleep(for: .seconds(1))
            if drags {
                try await dragDown(app, until: settings)
            } else {
                app.buttons["closeSettings"].firstMatch.tap()
            }
            XCTAssertTrue(settings.waitForNonExistence(timeout: 5), "設定關掉（往下拖：\(drags)）")
            try await assertVisible(gear, "關掉設定之後的齒輪（往下拖：\(drags)）")
        }
        attachScreenshot("zoom_gear_after")
    }

    /// 在設定裡換主題（RootView 重建整個分頁）再關掉：設定留在原本那一頁、關得掉、齒輪還在、再打開正常
    func testChangingTheThemeThenClosingSettings() async throws {
        let app = launch(["-startTab", "0"])
        let gear = app.navigationBars["今天"].buttons["設定"].firstMatch
        let settings = app.navigationBars["設定"], appearance = app.navigationBars["外觀"]
        XCTAssertTrue(gear.waitForExistence(timeout: 15))
        try await Task.sleep(for: .seconds(1))
        // 換兩次，最後回到霧藍（不影響其他測試）：第一次按關閉，第二次往下拖
        for (theme, drags) in [("ivory", false), ("mist", true)] {
            gear.tap()
            XCTAssertTrue(settings.waitForExistence(timeout: 5))
            try await Task.sleep(for: .seconds(1))
            app.buttons["外觀"].firstMatch.tap()
            XCTAssertTrue(appearance.waitForExistence(timeout: 5))
            let swatch = app.buttons["theme-\(theme)"]
            XCTAssertTrue(swatch.waitForExistence(timeout: 3))
            swatch.tap()
            try await Task.sleep(for: .seconds(1.2))
            XCTAssertTrue(appearance.exists, "換主題之後還在「外觀」")
            XCTAssertTrue(swatch.isSelected, "換成 \(theme)")
            attachScreenshot("zoom_theme_\(theme)")
            if drags {
                try await dragDown(app, until: appearance)
                XCTAssertTrue(appearance.waitForNonExistence(timeout: 5), "換主題之後往下拖關得掉")
            } else {
                appearance.buttons.element(boundBy: 0).tap()
                XCTAssertTrue(settings.waitForExistence(timeout: 5))
                app.buttons["closeSettings"].firstMatch.tap()
            }
            XCTAssertTrue(settings.waitForNonExistence(timeout: 5), "換主題之後關得掉")
            try await assertVisible(gear, "換成 \(theme) 再關掉之後的齒輪")
            attachScreenshot("zoom_theme_\(theme)_closed")
        }
        // 再打開一次：從第 1 層開始
        gear.tap()
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "換過主題之後還能再打開")
        app.buttons["closeSettings"].firstMatch.tap()
        XCTAssertTrue(settings.waitForNonExistence(timeout: 5))
        try await assertVisible(gear, "最後的齒輪")
    }

    /// ＋ → 新增動作：按取消、往下拖關閉，每次＋都還在，可以再打開
    func testThePlusStaysAfterClosingNewExercise() async throws {
        let app = launch(["-startTab", "2"])
        let plus = app.navigationBars["動作庫"].buttons["新增動作"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 15))
        try await assertVisible(plus, "一開始的＋")
        let name = app.textFields["動作名稱"]
        for drags in [false, true, false, true] {
            plus.tap()
            XCTAssertTrue(name.waitForExistence(timeout: 5), "點＋打開新增動作")
            try await Task.sleep(for: .seconds(1))
            if drags {
                try await dragDown(app, until: name)
            } else {
                app.buttons["取消"].firstMatch.tap()
            }
            XCTAssertTrue(name.waitForNonExistence(timeout: 5), "新增動作關掉（往下拖：\(drags)）")
            try await assertVisible(plus, "關掉新增動作之後的＋（往下拖：\(drags)）")
        }
        attachScreenshot("zoom_plus_after")
    }

    // MARK: - 共用

    private func launch(_ arguments: [String]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES"] + arguments)
        return app
    }

    /// 從 sheet 的導覽列往下拖到底；模擬器偶爾漏掉手勢，最多兩次
    private func dragDown(_ app: XCUIApplication, until element: XCUIElement) async throws {
        for _ in 0..<2 where element.exists {
            app.point(x: 201, y: 110).press(forDuration: 0.1, thenDragTo: app.point(x: 201, y: 820), withVelocity: .fast,
                                            thenHoldForDuration: 0)
            try await Task.sleep(for: .seconds(1.2))
        }
    }

    /// 按鈕點得到，而且截圖裡看得到圖示：按鈕中間那一塊最亮和最暗的灰階至少差 100（按鈕不見時是一片底色）
    private func assertVisible(_ button: XCUIElement, _ name: String) async throws {
        let hittable = await button.waitForHittable(true, timeout: 5)
        XCTAssertTrue(hittable, "\(name)：要點得到")
        try await Task.sleep(for: .seconds(1))
        let image = try XCTUnwrap(XCUIScreen.main.screenshot().image.cgImage)
        let scale = CGFloat(image.width) / XCUIApplication().frame.width
        let frame = button.frame.insetBy(dx: button.frame.width * 0.2, dy: button.frame.height * 0.2)
        let rect = CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale).integral
        let crop = try XCTUnwrap(image.cropping(to: rect))
        var pixels = [UInt8](repeating: 0, count: crop.width * crop.height)
        pixels.withUnsafeMutableBytes { buffer in
            CGContext(data: buffer.baseAddress, width: crop.width, height: crop.height, bitsPerComponent: 8, bytesPerRow: crop.width,
                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)?
                .draw(crop, in: CGRect(x: 0, y: 0, width: crop.width, height: crop.height))
        }
        let range = Int(pixels.max() ?? 0) - Int(pixels.min() ?? 0)
        if range < 100 { attachScreenshot("missing_\(name)") }
        XCTAssertGreaterThanOrEqual(range, 100, "\(name)：圖示要看得到（最亮和最暗差 \(range)）")
    }
}
