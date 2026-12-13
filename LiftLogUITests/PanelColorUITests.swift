import XCTest
import UIKit

/// CHANGE_21 §2：面板的重量和次數一律是主要文字色（textPrimary #F3F3F4），灰字預填的值也是（CHANGE_19～20 預填是次要文字色 #9C9DA3）。
/// 示範訓練的臥推第 1 組沒有輸入，大字 55 和次數 8 都是上一次的預填：截圖量那兩個數字最亮的像素
@MainActor
final class PanelColorUITests: XCTestCase {
    func testPrefilledNumbersUseThePrimaryTextColor() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchWithoutActiveWorkout(["-demoData", "YES", "-demoWorkout", "YES"])
        XCTAssertTrue(app.buttons["縮小"].waitForExistence(timeout: 15))
        let weight = app.textFields["panel-weight"], reps = app.textFields["panel-reps"]
        XCTAssertTrue(weight.waitForExistence(timeout: 5) && reps.exists)
        try await Task.sleep(for: .seconds(1.5))
        // 還沒輸入：值是預填（完成按鈕上寫的就是它）
        XCTAssertTrue(app.buttons["completeCurrentSet"].label.contains("kg ×"), app.buttons["completeCurrentSet"].label)
        let shot = XCUIScreen.main.screenshot()
        let image = try XCTUnwrap(shot.image.cgImage)
        let scale = CGFloat(image.width) / app.frame.width
        for (field, name) in [(weight, "重量"), (reps, "次數")] {
            let brightest = try brightestGray(in: field.frame, of: image, scale: scale)
            // 主要文字色約 243，次要文字色約 157（反鋸齒只會更暗）
            XCTAssertGreaterThan(brightest, 225, "\(name)的數字要是主要文字色：最亮 \(brightest)")
        }
        attachScreenshot("V4_panel_white_numbers")

        app.terminate()
        app.launchArguments = ["-discardActive", "YES"]
        app.launch()
        try await Task.sleep(for: .seconds(3))
    }

    /// frame（點）裡最亮像素的灰階（0～255，RGB 平均）
    private func brightestGray(in frame: CGRect, of image: CGImage, scale: CGFloat) throws -> Int {
        let rect = CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale)
            .integral.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let crop = try XCTUnwrap(image.cropping(to: rect))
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
        var brightest = 0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            brightest = max(brightest, (Int(pixels[i]) + Int(pixels[i + 1]) + Int(pixels[i + 2])) / 3)
        }
        return brightest
    }
}
