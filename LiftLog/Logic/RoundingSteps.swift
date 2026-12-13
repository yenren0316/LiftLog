import Foundation

/// 每格重量和強度換算表的進位單位（設定頁可改，每個動作也可以自己設，CHANGE_21 §5-1）
nonisolated enum RoundingSteps {
    static let barbellKgKey = "round.barbell.kg"
    static let barbellLbsKey = "round.barbell.lbs"
    static let otherKgKey = "round.other.kg"
    static let otherLbsKey = "round.other.lbs"
    static let barbellKgDefault = 2.5
    static let barbellLbsDefault = 5.0
    static let otherKgDefault = 1.0
    static let otherLbsDefault = 2.5

    /// 每格重量的選項（CHANGE_21 §5-1）：另外可以自訂
    static func choices(unit: WeightUnit) -> [Double] {
        unit == .kg ? [0.5, 1, 1.25, 2, 2.5, 5] : [1, 2.5, 5, 10]
    }

    /// 每格重量：全 App 只有這個來源（CHANGE_21 S4）。重量尺的一格、−／＋、DE 建議重量和強度換算表的進位都從這裡來。
    /// custom 是動作自己的每格重量（Exercise.weightStepKg／Lbs）；沒有時是設定頁的進位（設定 → 單位與進位）：槓鈴或其他器材、kg 或 lbs
    static func step(equipment: Equipment, unit: WeightUnit, custom: Double? = nil, defaults: UserDefaults = .standard) -> Double {
        if let custom, custom > 0 { return custom }
        func value(_ key: String, _ fallback: Double) -> Double {
            defaults.object(forKey: key) == nil ? fallback : defaults.double(forKey: key)
        }
        switch (equipment == .barbell, unit) {
        case (true, .kg): return value(barbellKgKey, barbellKgDefault)
        case (true, .lbs): return value(barbellLbsKey, barbellLbsDefault)
        case (false, .kg): return value(otherKgKey, otherKgDefault)
        case (false, .lbs): return value(otherLbsKey, otherLbsDefault)
        }
    }
}
