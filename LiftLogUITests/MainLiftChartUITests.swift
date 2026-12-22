import XCTest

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
}
