import Foundation
import CoreGraphics

/// 重量轉盤（CHANGE_19 §3，參考 (Not Boring) Camera 的觸覺轉盤）：左右拖曳，像撥一把尺。
/// 值用目前的單位（kg 或 lbs）；每一格是設定頁的進位（槓鈴 2.5 kg／5 lb，其他器材 1 kg／2.5 lb，RoundingSteps），
/// 往左拖重量變大。純邏輯，畫面在 Views/Workout/CurrentSetPanel.swift
nonisolated enum WeightDial {
    /// 兩格之間的距離（pt）
    static let spacing: CGFloat = 14

    /// 拖曳的水平位移換成走了幾格：往左（負的位移）是加重
    static func steps(translation: CGFloat, spacing: CGFloat = spacing) -> Int {
        Int((-translation / spacing).rounded())
    }

    /// 從 start 走 steps 格：先對齊格子（42.6 kg、每格 2.5 → 42.5），再限制在範圍內。steps 為 0 時不改（不對齊）
    static func value(start: Double, steps: Int, step: Double, range: ClosedRange<Double>) -> Double {
        guard steps != 0, step > 0 else { return start }
        let snapped = (start / step).rounded() * step + Double(steps) * step
        return min(max(snapped, range.lowerBound), range.upperBound)
    }

    /// 可以轉到的範圍（目前的單位）：可以記負數的動作（輔助引體向上）往下到 −200，其他不小於 0
    static func range(allowsNegative: Bool) -> ClosedRange<Double> {
        allowsNegative ? -200...999 : 0...999
    }

    /// 長刻度的間隔（目前的單位）：2.5 → 10、5 → 20、1 → 5
    static func majorEvery(step: Double) -> Double {
        step * (step < 2 ? 5 : 4)
    }

    /// 刻度：中心那一格（value 對齊格子）往兩邊各 count 格，不超出範圍。offset 是距離中心第幾格
    static func ticks(around value: Double, step: Double, count: Int,
                      range: ClosedRange<Double>) -> [(offset: Int, value: Double, isMajor: Bool)] {
        guard step > 0 else { return [] }
        let base = (value / step).rounded() * step
        let major = majorEvery(step: step)
        return (-count...count).compactMap { offset in
            let v = base + Double(offset) * step
            guard range.contains(v) else { return nil }
            let remainder = abs(v.truncatingRemainder(dividingBy: major))
            return (offset, v, remainder < 0.001 || abs(remainder - major) < 0.001)
        }
    }

    /// 次數：1～99
    static func reps(_ reps: Int?, by delta: Int) -> Int {
        min(max((reps ?? 0) + delta, 1), 99)
    }
}
