import Foundation
import SwiftUI
import Testing
@testable import LiftLog

/// CHANGE_19 §4：新紀錄的手繪圈。一筆畫、繞一圈多一點（起點和終點不重合，看起來是手畫的）、
/// 每次都一樣（沒有亂數）、大致貼著數字的外框
@MainActor
struct HandDrawnCircleTests {
    private let rect = CGRect(x: 0, y: 0, width: 160, height: 60)

    private func points(_ path: Path) -> [CGPoint] {
        var result: [CGPoint] = []
        path.forEach { element in
            switch element {
            case .move(let p), .line(let p): result.append(p)
            default: break
            }
        }
        return result
    }

    @Test func oneLooseStrokeAroundTheNumber() {
        let path = HandDrawnCircle().path(in: rect)
        let pts = points(path)
        #expect(pts.count == 73)
        // 起點和終點不重合：繞超過一圈
        let start = pts.first!, end = pts.last!
        #expect(hypot(start.x - end.x, start.y - end.y) > 4)
        // 大致貼著外框：最多超出 15%
        let bounds = path.boundingRect
        #expect(bounds.width > rect.width * 0.9 && bounds.width < rect.width * 1.3)
        #expect(bounds.height > rect.height * 0.9 && bounds.height < rect.height * 1.3)
        #expect(abs(bounds.midX - rect.midX) < rect.width * 0.1 && abs(bounds.midY - rect.midY) < rect.height * 0.1)
    }

    @Test func theSameEveryTime() {
        #expect(points(HandDrawnCircle().path(in: rect)) == points(HandDrawnCircle().path(in: rect)))
    }
}
