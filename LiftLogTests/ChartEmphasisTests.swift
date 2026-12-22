import Foundation
import SwiftUI
import UIKit
import Testing
@testable import LiftLog

/// CHANGE_14 §3：單一數列的圖表用強調色；長條圖只有重點的那一根維持原色（CHANGE_23 §4）
@MainActor
struct ChartEmphasisTests {
    /// 顏色的 0xRRGGBB 和不透明度（App 固定深色）
    private func rgba(_ color: Color) -> (hex: UInt32, alpha: Double) {
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> UInt32 { UInt32((min(max(v, 0), 1) * 255).rounded()) }
        return (byte(r) << 16 | byte(g) << 8 | byte(b), Double(a))
    }

    @Test func singleSeriesChartsUseTheAccent() {
        // 目前主題的強調色（Theme 的 token 每次取色都讀目前的主題）
        let accent = AppTheme.load().palette.accent
        #expect(rgba(ChartEmphasis.series).hex == accent)
        #expect(rgba(ChartEmphasis.series).alpha == 1)
    }

    @Test func barsHighlightTheLatestOrTheSelectedOne() {
        func opacities(selected: Int?) -> [Double] {
            (0..<4).map { ChartEmphasis.barOpacity(index: $0, selected: selected, count: 4) }
        }
        let dim = ChartEmphasis.dimmedOpacity
        // 沒有選取：最新一段（最右邊）維持原色
        #expect(opacities(selected: nil) == [dim, dim, dim, 1])
        // 選取時：只有選到的那一根，最新一段也變淡
        #expect(opacities(selected: 1) == [dim, 1, dim, dim])
        #expect(opacities(selected: 3) == [dim, dim, dim, 1])
        // 折線圖：選到的那一點放大
        #expect(ChartEmphasis.selectedPointSize > ChartEmphasis.pointSize * 2)
    }
}
