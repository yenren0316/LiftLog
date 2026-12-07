import SwiftUI

/// 手繪的圈（CHANGE_19 §4，參考 grug 的手繪筆觸）：一筆畫的鬆散橢圓，繞一圈多一點、起點和終點不重合。
/// 每次畫出來都一樣（不用亂數）；用 trim 從 0 到 1 就是「畫」的動畫
nonisolated struct HandDrawnCircle: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let turns = 1.12
        let segments = 72
        var path = Path()
        for index in 0...segments {
            let t = Double(index) / Double(segments)
            // 從左下方起筆，順時針；越畫越往外一點，半徑有輕微的起伏
            let theta = (-200 + 360 * turns * t) * .pi / 180
            let grow = 1 + 0.07 * t
            let rx = rect.width / 2 * grow * (1 + 0.04 * sin(3 * theta))
            let ry = rect.height / 2 * grow * (1 + 0.05 * cos(2 * theta))
            let point = CGPoint(x: center.x + rx * cos(theta), y: center.y + ry * sin(theta))
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}
