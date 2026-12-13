import Foundation

/// 一組的一個值（表格的欄位、面板的大字和 −／＋）
nonisolated enum SetField: Int, CaseIterable, Sendable {
    case weight, reps, seconds, incline, speed, minutes

    /// 表格的欄位（編輯過去的訓練）
    static func fields(for logType: LogType) -> [SetField] {
        switch logType {
        case .weight, .assisted: [.weight, .reps]
        case .bodyweight: [.reps, .weight]
        case .timed: [.seconds, .weight]
        case .cardio: [.incline, .speed, .minutes]
        }
    }

    var isDecimal: Bool { self != .reps && self != .seconds }
}

/// 「目前這組」面板的欄位（CHANGE_21 §1-3）：五種組在面板上各自輸入哪些值、一格多少、可以調到多少。
/// - 主要的值是大字和重量尺（兩旁 −、＋），和 CHANGE_19 的重量一樣：重量型、輔助型是重量；自重是次數；計時是秒數；跑步機是分鐘。
/// - 其他的值各一列 −、＋，和 CHANGE_19 的次數一樣：次數、負重（自重、計時，選填）、坡度、速度。
/// - 每個數字都能點一下直接輸入（CHANGE_21 §5-2），輸入的值原樣保留；之後走一格時才對齊格子。
/// 重量的一格是這個動作的每格重量（RoundingSteps.step），其他的固定。純邏輯，畫面在 Views/Workout/CurrentSetPanel.swift
nonisolated enum SetPanel {
    struct Field: Equatable, Sendable {
        var field: SetField
        /// 一格（顯示的單位：重量依設定是 kg 或 lbs）
        var step: Double
        /// −、＋ 和重量尺可以調到的範圍（顯示的單位）。直接輸入不受限制
        var range: ClosedRange<Double>
        /// 重量尺每多少一個長刻度和數字（顯示的單位）
        var majorEvery: Double
    }

    struct Layout: Equatable, Sendable {
        var primary: Field
        var secondary: [Field]
    }

    /// weightStep：這個動作的每格重量（顯示的單位）
    static func layout(logType: LogType, equipment: Equipment, weightStep: Double) -> Layout {
        let major = WeightDial.majorEvery(step: weightStep)
        let allowsNegative = SetLogic.allowsNegativeLoad(logType: logType, equipment: equipment)
        let weight = Field(field: .weight, step: weightStep, range: WeightDial.range(allowsNegative: allowsNegative), majorEvery: major)
        let load = Field(field: .weight, step: weightStep, range: WeightDial.range(allowsNegative: false), majorEvery: major)
        let reps = Field(field: .reps, step: 1, range: 1...99, majorEvery: 5)
        switch logType {
        case .weight, .assisted:
            return Layout(primary: weight, secondary: [reps])
        case .bodyweight:
            return Layout(primary: reps, secondary: [load])
        case .timed:
            return Layout(primary: Field(field: .seconds, step: 5, range: 5...3600, majorEvery: 30), secondary: [load])
        case .cardio:
            return Layout(primary: Field(field: .minutes, step: 1, range: 1...300, majorEvery: 5),
                          secondary: [Field(field: .incline, step: 0.5, range: 0...30, majorEvery: 5),
                                      Field(field: .speed, step: 0.1, range: 0...30, majorEvery: 1)])
        }
    }

    /// 那一欄的值（重量換成顯示的單位）
    static func value(_ field: SetField, of v: SetValues, unit: WeightUnit) -> Double? {
        switch field {
        case .weight: v.weightKg.map { unit.displayRounded(unit.fromKg($0)) }
        case .reps: v.reps.map(Double.init)
        case .seconds: v.seconds
        case .incline: v.incline
        case .speed: v.speed
        case .minutes: v.minutes
        }
    }

    /// 寫進那一欄（重量從顯示的單位換回 kg；次數取整數）
    static func setting(_ field: SetField, to value: Double?, in v: SetValues, unit: WeightUnit) -> SetValues {
        var v = v
        switch field {
        case .weight: v.weightKg = value.map(unit.toKg)
        case .reps: v.reps = value.map { Int($0.rounded()) }
        case .seconds: v.seconds = value
        case .incline: v.incline = value
        case .speed: v.speed = value
        case .minutes: v.minutes = value
        }
        return v
    }

    /// −、＋ 和重量尺走 steps 格：先對齊格子再走（直接輸入的 31.8、每格 2.5 → 32.5），限制在範圍內。
    /// 沒有值時從 0 開始（重量 ＋ 一格是一格的重量、次數 ＋ 是 1）
    static func moved(_ value: Double?, by steps: Int, field: Field) -> Double {
        let start = value ?? 0
        guard steps != 0 else { return start }
        let next = WeightDial.value(start: start, steps: steps, step: field.step, range: field.range)
        // 0.1 這種格子會有浮點誤差（6.500000001）
        return (next * 1000).rounded() / 1000
    }

    /// 直接輸入的文字：「31.8」「-20」「31,8」「−20」；空白或看不懂時 nil。
    /// 次數取整數；次數、秒數、分鐘要大於 0，坡度、速度不小於 0；重量原樣（可以記負數的動作才打得出負號）
    static func parse(_ text: String, field: SetField) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "−", with: "-")
        guard let number = Double(cleaned), number.isFinite else { return nil }
        switch field {
        case .weight: return number
        case .reps: return number >= 1 ? number.rounded() : nil
        case .seconds, .minutes: return number > 0 ? number : nil
        case .incline, .speed: return number >= 0 ? number : nil
        }
    }

    /// 數字的文字：「42.6」「12」「6.5」；沒有值「—」
    static func text(_ value: Double?) -> String {
        value.map(Units.number) ?? "—"
    }

    /// 大字旁邊的單位：「kg」「kg（單顆）」「輔助 kg」「下」「下／邊」「秒」「分鐘」
    static func unitLabel(_ field: SetField, logType: LogType, unilateral: Bool, unit: WeightUnit, equipment: Equipment) -> String {
        switch field {
        case .weight: logType == .assisted ? "輔助 \(unit.symbol)" : unit.columnTitle(equipment: equipment)
        case .reps: unilateral ? "下／邊" : "下"
        case .seconds: "秒"
        case .minutes: "分鐘"
        case .incline: "%"
        case .speed: "km/h"
        }
    }

    /// −、＋ 那一列的名稱：「次數」「次／邊」「負重 kg」「坡度 %」「速度 km/h」
    static func rowTitle(_ field: SetField, unilateral: Bool, unit: WeightUnit) -> String {
        switch field {
        case .weight: "負重 \(unit.symbol)"
        case .reps: unilateral ? "次／邊" : "次數"
        case .seconds: "秒數"
        case .minutes: "分鐘"
        case .incline: "坡度 %"
        case .speed: "速度 km/h"
        }
    }

    /// VoiceOver 念的值：「42.5 公斤」「12 下」「45 秒」「30 分鐘」「6 %」「6.5 公里每小時」；沒有值「沒有」
    static func spoken(_ value: Double?, field: SetField, unit: WeightUnit) -> String {
        guard let value else { return "沒有" }
        let number = Units.number(value)
        return switch field {
        case .weight: "\(number) \(unit == .kg ? "公斤" : "磅")"
        case .reps: "\(number) 下"
        case .seconds: "\(number) 秒"
        case .minutes: "\(number) 分鐘"
        case .incline: "\(number) %"
        case .speed: "\(number) 公里每小時"
        }
    }

    /// −、＋ 的名稱（VoiceOver、UI 測試）：「加 2.5 kg」「減 2.5 kg」「多一下」「少一下」「加 5 秒」「加 0.5 坡度」
    static func stepLabel(_ field: Field, up: Bool, unit: WeightUnit) -> String {
        switch field.field {
        case .reps: up ? "多一下" : "少一下"
        case .weight: "\(up ? "加" : "減") \(Units.number(field.step)) \(unit.symbol)"
        case .seconds: "\(up ? "加" : "減") \(Units.number(field.step)) 秒"
        case .minutes: "\(up ? "加" : "減") \(Units.number(field.step)) 分鐘"
        case .incline: "\(up ? "加" : "減") \(Units.number(field.step)) 坡度"
        case .speed: "\(up ? "加" : "減") \(Units.number(field.step)) 速度"
        }
    }
}
