import Foundation

/// 一組的數值（不依賴 SwiftData，方便測試）
nonisolated struct SetValues: Equatable, Sendable {
    var kind: SetKind = .normal
    var weightKg: Double?
    var reps: Int?
    var incline: Double?
    var speed: Double?
    var minutes: Double?
    var seconds: Double?
    var isCompleted = false
    var completedAt: Date?
}

nonisolated enum SetLogic {
    // MARK: 上一次與預填

    /// 「上一次」依組的順序對應上次紀錄的同一組；沒有對應的組為 nil
    static func previous(at index: Int, lastSets: [SetValues]) -> SetValues? {
        lastSets.indices.contains(index) ? lastSets[index] : nil
    }

    /// 灰字預填值：有「上一次」就用它，沒有就用本次前一組（已輸入或已預填的值）
    static func placeholder(previous: SetValues?, priorInSession: SetValues?) -> SetValues? {
        previous ?? priorInSession
    }

    /// 下一組：依動作順序，第一個還沒打勾的組（第幾個動作、第幾組）；全部打勾時為 nil（WorkoutSession.nextSet 的計算）
    static func nextSet(_ completed: [[Bool]]) -> (item: Int, set: Int)? {
        for (item, sets) in completed.enumerated() {
            if let set = sets.firstIndex(of: false) { return (item, set) }
        }
        return nil
    }

    /// 打勾時採用的值：有輸入用輸入，沒輸入用預填
    static func resolved(entered: SetValues, placeholder: SetValues?) -> SetValues {
        var v = entered
        v.weightKg = entered.weightKg ?? placeholder?.weightKg
        v.reps = entered.reps ?? placeholder?.reps
        v.incline = entered.incline ?? placeholder?.incline
        v.speed = entered.speed ?? placeholder?.speed
        v.minutes = entered.minutes ?? placeholder?.minutes
        v.seconds = entered.seconds ?? placeholder?.seconds
        return v
    }

    /// 自重器材的重量型動作可以記負重（輔助引體向上：輔助 20 kg 記 −20 kg）
    static func allowsNegativeLoad(logType: LogType, equipment: Equipment) -> Bool {
        logType == .weight && equipment == .bodyweight
    }

    /// timed 型的負重是否必填（農夫走路這類負重行走）
    static func timedRequiresLoad(_ equipment: Equipment) -> Bool {
        [.dumbbell, .kettlebell, .barbell].contains(equipment)
    }

    /// 打勾需要的欄位是否齊全；不齊全時該列晃動、不標記完成
    /// 使用者有輸入任何數字（灰字預填不算）
    static func hasEnteredValues(_ v: SetValues) -> Bool {
        v.reps != nil || [v.weightKg, v.incline, v.speed, v.minutes, v.seconds].contains { $0 != nil }
    }

    static func canComplete(_ v: SetValues, logType: LogType, equipment: Equipment) -> Bool {
        switch logType {
        case .cardio:
            return v.minutes != nil
        case .assisted:
            return v.weightKg != nil && v.reps != nil
        case .weight:
            // 自重器材的動作不一定有重量
            return v.reps != nil && (v.weightKg != nil || equipment == .bodyweight)
        case .bodyweight:
            return v.reps != nil
        case .timed:
            return v.seconds != nil && (v.weightKg != nil || !timedRequiresLoad(equipment))
        }
    }

    // MARK: 完成訓練（實際的處理在 WorkoutActions.finish）

    enum IncompleteChoice {
        case deleteIncomplete
        case completeAll
    }

    // MARK: 紀錄

    /// 計算紀錄用的組：已完成的正式組或 MAX 組，不含熱身
    static func countsForRecord(_ s: SetValues) -> Bool {
        s.isCompleted && s.kind != .warmup
    }

    // MARK: 幾天前

    /// 最近一次完成組的時間：只計算已完成的組。全 App 只有這一個定義（CHANGE_18 S2：48 小時規則和「最久沒做」）；
    /// 沒有完成時間的已完成組（理論上只有很舊的資料）用那次訓練的時間 sessionDate
    static func lastCompletedDate(_ sets: [SetValues], sessionDate: Date? = nil) -> Date? {
        sets.filter(\.isCompleted).compactMap { $0.completedAt ?? sessionDate }.max()
    }
}

nonisolated enum SetFormat {
    /// 精簡格式：
    /// - 每組相同：「42.6 kg × 5 下 × 5 組」（只有一組時省略組數）
    /// - 每組不同：「60×5、65×3、70×1 (MAX)」
    /// - 跑步機：「坡度 12%・4.0 km/h・30 分」
    /// 熱身組不列入
    static func compact(_ sets: [SetValues], logType: LogType, unit: WeightUnit = .kg) -> String {
        let working = sets.filter { $0.kind != .warmup }
        guard !working.isEmpty else { return "—" }

        if logType == .cardio {
            return working.map(cardio).joined(separator: "、")
        }

        let first = working[0]
        let allSame = working.allSatisfy {
            $0.weightKg == first.weightKg && $0.reps == first.reps && $0.seconds == first.seconds && $0.kind == first.kind
        }
        if allSame {
            var parts: [String] = []
            if let w = first.weightKg { parts.append(weightText(w, logType: logType, unit: unit)) }
            if logType == .timed {
                if let s = first.seconds { parts.append("\(Units.number(s)) 秒") }
            } else if let r = first.reps {
                parts.append("\(r) 下")
            }
            if working.count > 1 { parts.append("\(working.count) 組") }
            var text = parts.isEmpty ? "\(working.count) 組" : parts.joined(separator: " × ")
            if first.kind == .max { text += " (MAX)" }
            return text
        }

        let prefix = logType == .assisted ? "輔助 " : ""
        return prefix + working.map { s in
            let amount: String = logType == .timed
                ? (s.seconds.map { "\(Units.number($0)) 秒" } ?? "—")
                : (s.reps.map(String.init) ?? "—")
            let text = s.weightKg.map { "\(unit.format(kg: $0))×\(amount)" } ?? amount
            return text + (s.kind == .max ? " (MAX)" : "")
        }.joined(separator: "、")
    }

    static func cardio(_ s: SetValues) -> String {
        var parts: [String] = []
        if let incline = s.incline { parts.append("坡度 \(Units.number(incline))%") }
        if let speed = s.speed { parts.append("\(speed.formatted(.number.precision(.fractionLength(1)))) km/h") }
        if let minutes = s.minutes { parts.append("\(Units.number(minutes)) 分") }
        return parts.isEmpty ? "—" : parts.joined(separator: "・")
    }

    /// 一組會記錄的值（CHANGE_16 §1，即時動態的「下一組」）：欄位的順序和名稱跟訓練畫面一樣
    /// （kg｜次、輔助 kg｜次、次｜負重、秒｜負重、坡度｜速度｜分鐘），重量的寫法和摘要（compact）同一個函式。
    /// 「32.5 kg × 3」「-20 kg × 5」「輔助 19 kg × 5」「12 下」「+10 kg × 12」「45 秒」「+24 kg × 60 秒」
    /// 「坡度 12・速度 5.5・30 分鐘」；有重量時次數寫「× 3」，沒有重量時「12 下」。沒有任何值時為 nil
    static func single(_ v: SetValues, logType: LogType, unit: WeightUnit) -> String? {
        if logType == .cardio {
            let parts = cardioFields(v)
            return parts.isEmpty ? nil : parts.joined(separator: "・")
        }
        let weight = v.weightKg.map { weightText($0, logType: logType, unit: unit) }
        let amount = logType == .timed
            ? v.seconds.map { "\(Units.number($0)) 秒" }
            : v.reps.map { weight == nil ? "\($0) 下" : String($0) }
        switch (weight, amount) {
        case let (w?, a?): return "\(w) × \(a)"
        case let (w?, nil): return w
        case let (nil, a?): return a
        case (nil, nil): return nil
        }
    }

    /// 有氧的欄位，順序跟訓練畫面一樣：「坡度 12」「速度 5.5」「30 分鐘」；沒有值的不列
    private static func cardioFields(_ v: SetValues) -> [String] {
        [v.incline.map { "坡度 \(Units.number($0))" }, v.speed.map { "速度 \(Units.number($0))" },
         v.minutes.map { "\(Units.number($0)) 分鐘" }].compactMap { $0 }
    }

    /// 訓練報告的一組（CHANGE_25 §3）：一行列很多組，不寫重量單位（報告開頭寫明）；數字和 single、compact 用同樣的換算。
    /// 「60×5」、輔助和負重量「輔助 20×5」、自重「12 下」、自重加負重「+10×12」、「45 秒」「+24×60 秒」、
    /// 「坡度 12、速度 4、30 分鐘」。缺的次數、秒數、分鐘和應該要有的重量（舊紀錄）寫「？」
    static func listed(_ v: SetValues, logType: LogType, equipment: Equipment, unit: WeightUnit) -> String {
        if logType == .cardio {
            return (cardioFields(v) + (v.minutes == nil ? ["？ 分鐘"] : [])).joined(separator: "、")
        }
        let timed = logType == .timed
        let amount = (timed ? v.seconds.map(Units.number) : v.reps.map(String.init)) ?? "？"
        guard let weight = listedWeight(v.weightKg, logType: logType, equipment: equipment, unit: unit) else {
            return timed ? "\(amount) 秒" : "\(amount) 下"
        }
        return "\(weight)×\(amount)" + (timed ? " 秒" : "")
    }

    /// listed 的重量；nil 是不用寫（自重）
    private static func listedWeight(_ kg: Double?, logType: LogType, equipment: Equipment, unit: WeightUnit) -> String? {
        // 沒有負重也可以完成的動作（SetLogic.canComplete）：自重器材、自重次數、不是負重行走的計時
        let optional = switch logType {
        case .weight: equipment == .bodyweight
        case .bodyweight: true
        case .timed: !SetLogic.timedRequiresLoad(equipment)
        case .assisted, .cardio: false
        }
        guard let kg else {
            if optional { return nil }
            return logType == .assisted ? "輔助 ？" : "？"
        }
        let text = unit.format(kg: abs(kg))
        if kg < 0 { return "輔助 \(text)" }
        switch logType {
        case .assisted: return kg == 0 ? "自重" : "輔助 \(text)"
        case .weight where !optional: return text
        case .weight, .bodyweight, .timed, .cardio: return kg == 0 ? nil : "+\(text)"
        }
    }

    private static func weightText(_ w: Double, logType: LogType, unit: WeightUnit) -> String {
        switch logType {
        case .assisted: w == 0 ? "自重" : "輔助 \(unit.formatWithUnit(kg: w))"
        case .bodyweight, .timed: "+\(unit.formatWithUnit(kg: w))"
        default: unit.formatWithUnit(kg: w)
        }
    }
}

/// 訓練名稱（CHANGE_07 C-5）：自動產生的名稱是訓練目的
nonisolated enum SessionTitle {
    /// 有日型：「下肢最大肌力・深蹲」（主項是角色為 ME／DE 主項的第一個動作，沒有就不加）。
    /// 沒有日型：依上肢和下肢分類的動作推算「下肢訓練／上肢訓練／全身訓練」（忽略核心、補強、有氧）；
    /// 只有有氧「有氧」；沒有任何動作或推算不出來「訓練」
    static func purpose(dayType: DayType?, mainName: String?, categories: [ExerciseCategory]) -> String {
        if let dayType {
            let base = switch dayType {
            case .meLower: "下肢最大肌力"
            case .meUpper: "上肢最大肌力"
            case .deLower: "下肢速度與爆發"
            case .deUpper: "上肢速度與爆發"
            }
            return mainName.map { "\(base)・\($0)" } ?? base
        }
        if !categories.isEmpty, categories.allSatisfy({ $0 == .cardio }) { return "有氧" }
        switch Region.infer(categories) {
        case .lower: return "下肢訓練"
        case .upper: return "上肢訓練"
        case .full: return "全身訓練"
        case .unspecified: return "訓練"
        }
    }

    /// CHANGE_07 之前的自動名稱：動作名稱以「＋」連接；超過 3 個時顯示前兩個加「等 N 項」（舊備份匯入時產生）
    static func legacyAutomatic(_ names: [String]) -> String {
        if names.count > 3 {
            return names.prefix(2).joined(separator: "＋") + " 等 \(names.count) 項"
        }
        return names.joined(separator: "＋")
    }

    /// 名稱符合舊的自動格式：空白、動作名稱（或別名）用「＋」串起來、或「A＋B 等 N 項」
    static func isLegacyAutomatic(_ title: String, exerciseNames: Set<String>) -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return true }
        var head = trimmed
        if let range = trimmed.range(of: #" 等 \d+ 項$"#, options: .regularExpression) {
            head = String(trimmed[..<range.lowerBound])
        }
        let parts = head.split(separator: "＋").map { $0.trimmingCharacters(in: .whitespaces) }
        return !parts.isEmpty && parts.allSatisfy(exerciseNames.contains)
    }
}
