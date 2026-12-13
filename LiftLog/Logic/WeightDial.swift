import Foundation
import CoreGraphics

/// 重量尺（CHANGE_19 §3 的重量轉盤，CHANGE_21 §5-3 改成系統的捲動視圖）：左右捲動，像撥一把尺，停下來時對齊格子。
/// 值用目前的單位（kg 或 lbs）；重量的一格是這個動作的每格重量（RoundingSteps.step，CHANGE_21 §5-1），
/// 往左捲重量變大。第 k 格的值是 k × 一格。純邏輯，畫面在 Views/Workout/CurrentSetPanel.swift
nonisolated enum WeightDial {
    /// 兩格之間的距離（pt）
    static let spacing: CGFloat = 14

    /// 範圍內的格子（第 k 格是 k × step）
    static func indices(step: Double, range: ClosedRange<Double>) -> ClosedRange<Int> {
        guard step > 0 else { return 0...0 }
        let low = Int((range.lowerBound / step - 1e-9).rounded(.up))
        let high = Int((range.upperBound / step + 1e-9).rounded(.down))
        return low...max(low, high)
    }

    /// 第 k 格的值（去掉 0.1 這種格子的浮點誤差）
    static func value(index: Int, step: Double) -> Double {
        (Double(index) * step * 1000).rounded() / 1000
    }

    /// 最接近 value 的格子（直接輸入的 31.8、每格 2.5 → 32.5 那一格；尺停在那裡，值不變，捲動了才換）
    static func index(nearest value: Double, step: Double, in indices: ClosedRange<Int>) -> Int {
        guard step > 0 else { return indices.lowerBound }
        return min(max(Int((value / step).rounded()), indices.lowerBound), indices.upperBound)
    }

    /// 捲動的位置換成中間是哪一格：第一格（first）在中間時位移是 −leadingInset，之後每格 spacing
    static func index(offset: CGFloat, leadingInset: CGFloat, first: Int, spacing: CGFloat = spacing) -> Int {
        first + Int(((offset + leadingInset) / spacing).rounded())
    }

    /// 長刻度（寫數字的那幾格）：值是 major 的倍數
    static func isMajor(index: Int, step: Double, major: Double) -> Bool {
        guard major > 0 else { return false }
        let remainder = abs(value(index: index, step: step).truncatingRemainder(dividingBy: major))
        return remainder < 0.001 || abs(remainder - major) < 0.001
    }

    /// 從 start 走 steps 格，限制在範圍內。steps 為 0 時不改（不對齊）。
    /// start 不在格子上時（直接輸入的 31.8，CHANGE_21 §5-2），第一格走到那個方向最近的格子：每格 2.5，＋ 是 32.5、− 是 30
    static func value(start: Double, steps: Int, step: Double, range: ClosedRange<Double>) -> Double {
        guard steps != 0, step > 0 else { return start }
        let position = start / step
        let index: Double
        if abs(position - position.rounded()) < 1e-6 {
            index = position.rounded() + Double(steps)
        } else if steps > 0 {
            index = position.rounded(.up) + Double(steps - 1)
        } else {
            index = position.rounded(.down) + Double(steps + 1)
        }
        return min(max(index * step, range.lowerBound), range.upperBound)
    }

    /// 可以轉到的範圍（目前的單位）：可以記負數的動作（輔助引體向上）往下到 −200，其他不小於 0
    static func range(allowsNegative: Bool) -> ClosedRange<Double> {
        allowsNegative ? -200...999 : 0...999
    }

    /// 長刻度的間隔（目前的單位）：2.5 → 10、5 → 20、1 → 5
    static func majorEvery(step: Double) -> Double {
        step * (step < 2 ? 5 : 4)
    }
}
