import XCTest
import UIKit

/// CHANGE_19 §5：統計的「主項進步」最上面的大圖。示範資料 90 天內有臥推、深蹲、傳統硬舉；
/// 點主項換圖，點圖浮出那一週的數字（和其他圖表同一套 chartDateSelection，2 秒後消失）
@MainActor
final class MainLiftChartUITests: XCTestCase {
    func testSwitchingTheMainAndPeekingAWeek() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-startTab", "1", "-historySegment", "stats"])
        let chart = app.descendants(matching: .any)["mainLiftChart"].firstMatch
        XCTAssertTrue(chart.waitForExistence(timeout: 15), "主項進步要有大圖")
        // 等從左到右畫完
        try await Task.sleep(for: .seconds(1.5))
        attachScreenshot("V5_stats_main_lift")

        // 換一個主項：圖的標籤跟著換
        let first = chart.label
        let other = ["臥推", "深蹲", "傳統硬舉"].first { !first.hasPrefix($0) && app.buttons[$0].exists }
        let name = try XCTUnwrap(other, "要有其他主項可以選：\(first)")
        app.buttons[name].tap()
        try await Task.sleep(for: .seconds(1.2))
        XCTAssertTrue(chart.label.hasPrefix(name), "換成 \(name)：\(chart.label)")

        let details = app.buttons["mainLiftDetail"].firstMatch
        XCTAssertTrue(details.label.contains(name), "動作詳情要跟著選取的主項改變")
        // 點圖的右邊（最近的週）：浮出那一週的數字
        var value = ""
        for _ in 0..<2 where value.isEmpty {
            chart.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.6)).tap()
            for _ in 0..<8 where value.isEmpty {
                try await Task.sleep(for: .milliseconds(150))
                value = chart.value as? String ?? ""
            }
        }
        XCTAssertTrue(value.contains("那週") && value.contains("kg"), "點圖沒有浮出數字：「\(value)」")
        attachScreenshot("V5_stats_main_lift_peek")
        try await Task.sleep(for: .seconds(2.5))
        XCTAssertEqual(chart.value as? String ?? "", "", "2 秒後消失")
        details.tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
    }

    /// 主項多到一列放不下時，膠囊在卡片裡面捲動，不能畫到卡片外面（卡片離螢幕邊緣 16 pt）。
    /// 示範資料有 5 個主項，放大字體後一定放不下；截圖比較同一列左右兩邊的留白和標題那一列的留白
    func testMainLiftCapsulesStayInsideTheCard() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-startTab", "1", "-historySegment", "stats",
                                        "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        let title = app.staticTexts["主項進步"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        try await Task.sleep(for: .seconds(1.5))
        let row = app.scrollViews["mainLiftPicker"].firstMatch
        XCTAssertTrue(row.exists, "主項的選單")
        let capsules = row.buttons.allElementsBoundByIndex
        let last = try XCTUnwrap(capsules.max { $0.frame.maxX < $1.frame.maxX })
        let first = try XCTUnwrap(capsules.min { $0.frame.minX < $1.frame.minX })
        XCTAssertGreaterThan(last.frame.maxX, app.frame.width - 16, "要有放不下的主項，這個測試才有意義")
        XCTAssertEqual(first.frame.minX, title.frame.minX, accuracy: 1, "第一個膠囊和標題對齊")
        attachScreenshot("main_lift_picker_start")
        try assertMarginsAreEmpty(app, rowY: first.frame.midY, emptyY: title.frame.midY, "還沒捲動")

        // 往左捲到底：最後一個主項整個看得到，左邊也不能跑出卡片
        for _ in 0..<4 where last.frame.maxX > app.frame.width - 16 {
            app.point(x: app.frame.width * 0.8, y: first.frame.midY)
                .press(forDuration: 0.05, thenDragTo: app.point(x: app.frame.width * 0.2, y: first.frame.midY))
            try await Task.sleep(for: .seconds(1))
        }
        XCTAssertLessThanOrEqual(last.frame.maxX, app.frame.width - 16, "捲得到最後一個主項")
        attachScreenshot("main_lift_picker_end")
        try assertMarginsAreEmpty(app, rowY: last.frame.midY, emptyY: title.frame.midY, "捲到最後")
    }

    /// 卡片外面左右各 12 pt 的留白：rowY 那一列的顏色要和 emptyY（沒有膠囊的高度）一樣
    private func assertMarginsAreEmpty(_ app: XCUIApplication, rowY: CGFloat, emptyY: CGFloat, _ message: String) throws {
        let image = try XCTUnwrap(XCUIScreen.main.screenshot().image.cgImage)
        let scale = CGFloat(image.width) / app.frame.width
        for (x, side) in [(CGFloat(1), "左邊"), (app.frame.width - 13, "右邊")] {
            let row = try meanColor(of: image, in: CGRect(x: x, y: rowY - 4, width: 12, height: 8), scale: scale)
            let empty = try meanColor(of: image, in: CGRect(x: x, y: emptyY - 4, width: 12, height: 8), scale: scale)
            let difference = zip(row, empty).map { abs($0 - $1) }.max() ?? 0
            XCTAssertLessThan(difference, 3, "\(message)：\(side)的留白有東西，\(row)，空的地方是 \(empty)")
        }
    }

    /// rect（點）裡的平均顏色（RGB，0～255）
    private func meanColor(of image: CGImage, in rect: CGRect, scale: CGFloat) throws -> [Double] {
        let crop = try XCTUnwrap(image.cropping(to: CGRect(x: rect.minX * scale, y: rect.minY * scale,
                                                           width: rect.width * scale, height: rect.height * scale).integral))
        let width = crop.width, height = crop.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(crop, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        XCTAssertTrue(drawn)
        return (0..<3).map { channel in
            stride(from: channel, to: pixels.count, by: 4).reduce(0.0) { $0 + Double(pixels[$1]) } / Double(width * height)
        }
    }
}
