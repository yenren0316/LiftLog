import Foundation

/// 「上次」「上一次」的寫法（CHANGE_21 §3、§6）：全 App 顯示上一次紀錄的地方（面板、編輯過去訓練的表格、接下來、
/// 縮起來的動作、處方說明、建立菜單、「下一次」卡）只呼叫這裡（S5）。
/// - 有重量：「重量 × 次數」；只有空間放重量的一行摘要寫「上次 25 kg」。
/// - 重量是 0 或沒有重量：只寫次數「8 下」（CHANGE_21 以前寫「上次 0 kg」）。
/// - 計時「45 秒」；跑步機「30 分鐘」。
/// - 負重量（輔助引體向上）和輔助型照原本的寫法，一行摘要也帶次數：「−20 kg × 5」「輔助 19 kg × 5」。
/// - 後面是那次訓練的日期（§3）：今天、昨天、同一年「11/30」、不同年「2025/11/30」（CHANGE_10 §0-6 起是角色）
nonisolated enum LastTime {
    enum Place {
        /// 「上一次」底下（面板、表格的欄）：單位在旁邊的大字或欄名，數字不帶單位。「42.6 × 3・11/30」「−20 × 5・今天」
        case column
        /// 一行摘要：前面加「上次」、帶單位，有重量時只寫重量。「上次 25 kg・11/30」「上次 8 下・昨天」
        case line
    }

    /// 一組上一次的值加日期；沒有任何可以寫的值時為 nil
    static func text(_ values: SetValues, date: Date?, logType: LogType, unit: WeightUnit, place: Place,
                     now: Date = .now, calendar: Calendar = .current) -> String? {
        guard let value = value(values, logType: logType, unit: unit, place: place) else { return nil }
        let text = place == .line ? "上次 \(value)" : value
        return [text, date.map { day($0, now: now, calendar: calendar) }].compactMap { $0 }.joined(separator: "・")
    }

    /// 一行摘要用的代表組（SlotAdvice）：最重的一組；沒有重量時次數最多的一組；計時最久的一組；跑步機最後一組。熱身組不算
    static func representative(_ sets: [SetValues], logType: LogType) -> SetValues? {
        let working = sets.filter { $0.kind != .warmup }
        switch logType {
        case .cardio:
            return working.last
        case .timed:
            return working.max { ($0.seconds ?? 0) < ($1.seconds ?? 0) }
        case .weight, .assisted, .bodyweight:
            let weighted = working.filter { ($0.weightKg ?? 0) != 0 }
            if let heaviest = weighted.max(by: Self.lighter) { return heaviest }
            return working.max { ($0.reps ?? 0) < ($1.reps ?? 0) }
        }
    }

    /// 比較重量，一樣重時比次數
    private static func lighter(_ a: SetValues, _ b: SetValues) -> Bool {
        let wa = a.weightKg ?? 0, wb = b.weightKg ?? 0
        if wa != wb { return wa < wb }
        return (a.reps ?? 0) < (b.reps ?? 0)
    }

    /// 日期：今天、昨天、同一年「11/30」、不同年「2025/11/30」（以日曆日計算）
    static func day(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        switch RelativeDay.days(since: date, now: now, calendar: calendar) ?? 0 {
        case 0: return "今天"
        case 1: return "昨天"
        default:
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            let sameYear = parts.year == calendar.component(.year, from: now)
            let monthDay = "\(parts.month ?? 0)/\(parts.day ?? 0)"
            return sameYear ? monthDay : "\(parts.year ?? 0)/\(monthDay)"
        }
    }

    /// 值的部分（不含「上次」和日期）
    static func value(_ v: SetValues, logType: LogType, unit: WeightUnit, place: Place) -> String? {
        if logType == .cardio { return v.minutes.map { "\(Units.number($0)) 分鐘" } }
        let seconds = v.seconds.map { "\(Units.number($0)) 秒" }
        // 沒有重量（或 0）：只寫次數或秒數
        guard let weight = v.weightKg, weight != 0 else { return logType == .timed ? seconds : v.reps.map { "\($0) 下" } }
        var number = unit.format(kg: weight)
        if place == .line { number += " \(unit.symbol)" }
        let signed = switch logType {
        case .assisted: "輔助 \(number)"
        case .bodyweight, .timed: "+\(number)"
        default: number
        }
        // 一行摘要的重量型只寫重量；負重量、輔助型、自重和計時的負重照原本的寫法帶次數或秒數（「上次 −20 kg × 5」）
        let showsAmount = place == .column || weight < 0 || logType != .weight
        guard showsAmount, let amount = logType == .timed ? seconds : v.reps.map(String.init) else { return signed }
        return "\(signed) × \(amount)"
    }
}
