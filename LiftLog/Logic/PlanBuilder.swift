import Foundation

// 建立菜單（共軛訓練）：三個問題的預設值、依日型和動作數決定的格子、每格的候選排序、主項輪替、ME 紀錄與建議重量。
// 全部是純邏輯，輸入是訓練紀錄的快照，方便測試。

// MARK: - 輸入

/// 已結束訓練的快照
nonisolated struct PlanHistory: Sendable {
    struct Item: Sendable {
        var exerciseID: UUID
        var category: ExerciseCategory
        var tags: [ExerciseTag] = []
        var role: Role
        /// 已完成的組
        var sets: [SetValues] = []
    }

    struct Session: Sendable {
        var id = UUID()
        var date: Date
        /// 訓練名稱（日曆的標籤用）
        var title = ""
        var region: Region = .unspecified
        var dayType: DayType?
        var items: [Item]
    }

    /// 由新到舊
    let sessions: [Session]
    /// 每個動作最近一次完成組的時間（CHANGE_18 §2，SetLogic.lastCompletedDate）：不分角色、日型。
    /// 48 小時規則和「最久沒做」都從這裡來（withLastDates 填進 PlanExercise.lastDate）
    let lastCompletedDates: [UUID: Date]

    init(_ sessions: [Session]) {
        self.sessions = sessions.sorted { $0.date > $1.date }
        var last: [UUID: Date] = [:]
        for session in sessions {
            for item in session.items {
                guard let date = SetLogic.lastCompletedDate(item.sets, sessionDate: session.date) else { continue }
                last[item.exerciseID] = max(last[item.exerciseID] ?? date, date)
            }
        }
        lastCompletedDates = last
    }

    /// 候選動作的 lastDate 一律從這裡填（建立菜單、換動作、統計快照的「下一次」）
    func withLastDates(_ exercises: [PlanExercise]) -> [PlanExercise] {
        exercises.map { exercise in
            var exercise = exercise
            exercise.lastDate = lastCompletedDates[exercise.id]
            return exercise
        }
    }

    /// 近 30 天的起點（RecentWindow：含今天共 30 個日曆日）
    static func windowStart(now: Date, calendar: Calendar = .current) -> Date {
        RecentWindow.start(now: now, calendar: calendar)
    }

    /// 近 30 天有幾次訓練符合條件
    func sessionCount(within now: Date, where match: (Item) -> Bool) -> Int {
        let start = Self.windowStart(now: now)
        return sessions.filter { $0.date >= start && $0.items.contains(where: match) }.count
    }

    /// 近 30 天符合條件的動作完成了幾組（不含熱身）
    func setCount(within now: Date, where match: (Item) -> Bool) -> Int {
        setCount(in: Self.windowStart(now: now)..<Date.distantFuture, where: match)
    }

    /// 這段期間符合條件的動作完成了幾組：打勾的正式組和 MAX 組，不含熱身（sessions 只有已結束的訓練）。
    /// 歷程平衡卡的近 30 天和「訓練狀態」的本週、上週同期（也是「今天」本週卡的組數）共用這一個
    func setCount(in range: Range<Date>, where match: (Item) -> Bool) -> Int {
        let items: [Item] = sessions.filter { range.contains($0.date) }.flatMap(\.items).filter(match)
        let sets: [SetValues] = items.flatMap(\.sets)
        return sets.filter { $0.isCompleted && $0.kind != .warmup }.count
    }

    /// 這段期間跑步機（有氧分類）完成的分鐘數：歷程的有氧卡和「訓練狀態」共用
    func cardioMinutes(in range: Range<Date>) -> Double {
        let items: [Item] = sessions.filter { range.contains($0.date) }.flatMap(\.items).filter { $0.category == .cardio }
        let sets: [SetValues] = items.flatMap(\.sets)
        return sets.filter(\.isCompleted).compactMap(\.minutes).reduce(0, +)
    }

    /// 某個動作每次訓練的紀錄，由新到舊
    func logs(for exerciseID: UUID) -> [ExerciseLog] {
        sessions.flatMap { s in
            s.items.filter { $0.exerciseID == exerciseID }.map { ExerciseLog(date: s.date, role: $0.role, sets: $0.sets) }
        }
    }
}

/// 一個動作在一次訓練裡的紀錄
nonisolated struct ExerciseLog: Sendable {
    var date: Date
    var role: Role
    var sets: [SetValues]
}

/// 候選動作的快照
nonisolated struct PlanExercise: Sendable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var category: ExerciseCategory
    var tags: [ExerciseTag]
    var isArchived = false
    /// 最近一次完成組的時間（PlanHistory.withLastDates）：48 小時規則和「最久沒做」共用
    var lastDate: Date?
    var meRotation: Int?
    var deRotation: Int?
    var logType: LogType = .weight
    /// 建議重量的進位依器材（槓鈴或其他）
    var equipment: Equipment = .other
    /// 動作自己的每格重量（CHANGE_21 §5-1，Exercise.weightStepKg／Lbs）；nil 是跟著設定頁
    var weightStepKg: Double?
    var weightStepLbs: Double?

    /// 每格重量（RoundingSteps.step：動作自己的，沒有時是設定頁的進位）
    func weightStep(unit: WeightUnit) -> Double {
        RoundingSteps.step(equipment: equipment, unit: unit, custom: unit == .kg ? weightStepKg : weightStepLbs)
    }

    func has(_ tag: ExerciseTag) -> Bool { tags.contains(tag) }
}

// MARK: - 三個答案：日型、動作數、跑步機

nonisolated struct PlanAnswers: Equatable, Sendable {
    var dayType: DayType
    var count: Int
    var cardio: Bool

    static let countOptions = [1, 2, 3]
}

nonisolated enum PlanDefaults {
    /// 動作數的預設依日型（CHANGE_18 §4）：ME 日 2 個、DE 日 3 個，不再沿用上一次；使用者每次都可以自己改
    static func count(for dayType: DayType) -> Int {
        dayType.isMaxEffort ? 2 : 3
    }

    static func answers(_ history: PlanHistory) -> PlanAnswers {
        let dayType = dayType(history)
        // 跑步機：和上一次訓練一樣
        return PlanAnswers(dayType: dayType, count: count(for: dayType),
                           cardio: history.sessions.first?.items.contains { $0.category == .cardio } ?? false)
    }

    /// 最近一次有日型的訓練的下一個日型；只做有氧的訓練和沒有日型的舊紀錄不算，都沒有時從 ME 下肢開始
    static func dayType(_ history: PlanHistory) -> DayType {
        history.sessions.lazy.compactMap(\.dayType).first?.next ?? .meLower
    }
}

// MARK: - 格子

/// 菜單裡的一格
nonisolated enum Slot: String, Hashable, Sendable, CaseIterable {
    case maxEffort, dynamicEffort, lowerAssist, pull, push, core, accessory, cardio

    var role: Role {
        switch self {
        case .maxEffort: .maxEffort
        case .dynamicEffort: .dynamicEffort
        case .lowerAssist: .lowerAssist
        case .pull: .pull
        case .push: .push
        case .core: .core
        case .accessory: .accessory
        case .cardio: .cardio
        }
    }

    var title: String { role.title }

    static func main(for dayType: DayType) -> Slot {
        dayType.isMaxEffort ? .maxEffort : .dynamicEffort
    }

    /// 訓練中換動作：依卡片的角色找回格子；CHANGE_04 的舊角色當作下肢輔助
    init(role: Role) {
        switch role {
        case .maxEffort: self = .maxEffort
        case .dynamicEffort: self = .dynamicEffort
        case .lowerAssist, .main, .explosive, .unilateral: self = .lowerAssist
        case .pull: self = .pull
        case .push: self = .push
        case .core: self = .core
        case .accessory: self = .accessory
        case .cardio: self = .cardio
        }
    }

    /// 下肢日：主項 → 下肢輔助 → 核心；上肢日：主項 → 拉 → ME 日補強、DE 日核心（CHANGE_18 §4）；加跑步機時最後再一格有氧。
    /// 主項本身是拉的動作（DE 上肢的爆發划船）時，「拉」改成「推」
    static func slots(for answers: PlanAnswers, mainCategory: ExerciseCategory?) -> [Slot] {
        let mainIsPull = mainCategory == .horizontalPull || mainCategory == .verticalPull
        let third: Slot = answers.dayType == .meUpper ? .accessory : .core
        let rest: [Slot] = answers.dayType.isLower ? [.lowerAssist, third] : [mainIsPull ? .push : .pull, third]
        return [main(for: answers.dayType)] + rest.prefix(max(answers.count - 1, 0)) + (answers.cardio ? [.cardio] : [])
    }
}

// MARK: - 候選動作

nonisolated struct PlanCandidate: Identifiable, Equatable, Sendable {
    var exercise: PlanExercise
    var daysSince: Int?
    var id: UUID { exercise.id }
    /// 未練過的動作標示「新」
    var isNew: Bool { daysSince == nil }
}

nonisolated struct RankedCandidates: Equatable, Sendable {
    var items: [PlanCandidate]
    /// 第一個（建議）的原因
    var reason: String?
    /// 主項格的替代（CHANGE_22 §1）：不在輪替表裡、器材被占用時改做的動作，排在輪替表後面，永遠不當建議
    var substitutes: [PlanCandidate] = []

    /// 這一格可以選的全部：輪替表（或候選池）＋替代
    var all: [PlanCandidate] { items + substitutes }
}

nonisolated enum PlanRanking {
    /// 某個日型主項格的第一個建議：「下一次」卡的建議主項、建立菜單主項格預設選的、「訓練狀態」的下次主項都用這個
    static func suggestedMain(for dayType: DayType, exercises: [PlanExercise], history: PlanHistory, now: Date = .now) -> PlanExercise? {
        candidates(for: Slot.main(for: dayType), dayType: dayType, exercises: exercises.filter { !$0.isArchived },
                   history: history, now: now).items.first?.exercise
    }

    /// 某一格的候選：已經選在其他格的動作（excluding）不列入；main 是這次選的主項（下肢輔助依它排序）。
    /// exercises 的 lastDate 要先用 PlanHistory.withLastDates 填好（48 小時規則和「最久沒做」都看它）
    static func candidates(for slot: Slot, dayType: DayType?, exercises: [PlanExercise], history: PlanHistory,
                           excluding: Set<UUID> = [], main: PlanExercise? = nil, now: Date = .now) -> RankedCandidates {
        let pool = exercises.filter { !$0.isArchived && !excluding.contains($0.id) }
        func ranked(_ list: [PlanExercise], reason: (PlanExercise) -> String?) -> RankedCandidates {
            // 48 小時內練過的排到最後（CHANGE_18 §2）；全部都在 48 小時內時照原本的順序
            let items = Recovery.deferringRecent(list, now: now)
                .map { PlanCandidate(exercise: $0, daysSince: Recency.daysSince($0.lastDate, now: now)) }
            guard let first = items.first else { return RankedCandidates(items: [], reason: nil) }
            return RankedCandidates(items: items, reason: reason(first.exercise) ?? stalenessReason(first))
        }

        switch slot {
        case .maxEffort, .dynamicEffort:
            guard let dayType else { return ranked(sortedByStaleness(pool.filter { $0.has(.main) })) { _ in nil } }
            let suggestion = Rotation(slot: slot, dayType: dayType, exercises: pool, history: history).suggestion(now: now)
            var result = ranked(suggestion.order) { _ in suggestion.reason }
            result.substitutes = Recovery.deferringRecent(substitutes(for: slot, dayType: dayType, pool: pool), now: now)
                .map { PlanCandidate(exercise: $0, daysSince: Recency.daysSince($0.lastDate, now: now)) }
            return result

        case .lowerAssist:
            let list = pool.filter { $0.category.isLower && !$0.has(.main) && !$0.has(.explosive) }
            let mainCategory = main.map(\.category).flatMap { $0.isLower ? $0 : nil }
            let sorted = sortedByStaleness(list) { e in
                [mainCategory == nil || e.category != mainCategory ? 0 : 1, e.has(.unilateral) ? 0 : 1]
            }
            return ranked(sorted) { first in
                var parts: [String] = []
                if let mainCategory, first.category != mainCategory {
                    parts.append("主項是\(mainCategory.subtitle ?? mainCategory.title)，換\(first.category.subtitle ?? first.category.title)")
                }
                if first.has(.unilateral) { parts.append("單邊") }
                return parts.isEmpty ? nil : parts.joined(separator: "・")
            }

        case .pull:
            let list = pool.filter { ($0.category == .horizontalPull || $0.category == .verticalPull) && !$0.has(.explosive) }
            let last = lastPullDirection(history)
            let preferred: ExerciseCategory = last == .horizontalPull ? .verticalPull : .horizontalPull
            let sorted = sortedByStaleness(list) { [$0.category == preferred ? 0 : 1] }
            return ranked(sorted) { first in
                guard first.category == preferred else { return nil }
                guard let last else { return "還沒有拉的紀錄，先做水平拉" }
                return "上次是\(direction(last))拉，這次換\(direction(preferred))"
            }

        case .push:
            let list = pool.filter {
                ($0.category == .horizontalPush || $0.category == .verticalPush) && !$0.has(.main) && !$0.has(.explosive)
            }
            return ranked(sortedByStaleness(list)) { _ in nil }

        case .core:
            return ranked(sortedByStaleness(pool.filter { $0.category == .core })) { _ in nil }

        case .accessory:
            return ranked(sortedByStaleness(pool.filter { $0.category == .accessory })) { _ in nil }

        case .cardio:
            // 固定是跑步機
            let list = pool.filter { $0.category == .cardio }.sorted { ($0.name == "跑步機" ? 0 : 1) < ($1.name == "跑步機" ? 0 : 1) }
            return ranked(list) { _ in "固定是跑步機" }
        }
    }

    /// 主項格的替代（CHANGE_22 §1）：同一個上下肢、不在這張輪替表裡的動作，最久沒做的在前。
    /// ME 只列有「主」標籤的（可以安全衝大重量），DE 只列有「爆」標籤的；使用者自己新增的動作加上標籤就會出現
    static func substitutes(for slot: Slot, dayType: DayType, pool: [PlanExercise]) -> [PlanExercise] {
        let isME = slot == .maxEffort
        return sortedByStaleness(pool.filter {
            (dayType.isLower ? $0.category.isLower : $0.category.isUpper)
                && (isME ? $0.meRotation : $0.deRotation) == nil
                && $0.has(isME ? .main : .explosive)
        })
    }

    /// 依優先條件排序，條件相同時最久沒做的在前（沒練過算最久），再依名稱
    static func sortedByStaleness(_ list: [PlanExercise], keys: (PlanExercise) -> [Int] = { _ in [] }) -> [PlanExercise] {
        list.sorted { a, b in
            let (ka, kb) = (keys(a), keys(b))
            if ka != kb { return ka.lexicographicallyPrecedes(kb) }
            switch (a.lastDate, b.lastDate) {
            case (nil, nil): break
            case (nil, _): return true
            case (_, nil): return false
            case let (da?, db?) where da != db: return da < db
            default: break
            }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    private static func stalenessReason(_ candidate: PlanCandidate) -> String {
        guard let days = candidate.daysSince else { return "還沒練過" }
        return "最久沒做（\(RelativeDay.text(days))）"
    }

    /// 上次拉的方向：最近一筆角色為「拉」的紀錄的動作分類
    static func lastPullDirection(_ history: PlanHistory) -> ExerciseCategory? {
        for session in history.sessions {
            if let pull = session.items.last(where: { $0.role == .pull }) { return pull.category }
        }
        return nil
    }

    /// 「上肢水平拉」→「水平」
    private static func direction(_ category: ExerciseCategory) -> String {
        category == .verticalPull || category == .verticalPush ? "垂直" : "水平"
    }

    // MARK: 整份菜單

    struct SlotState: Equatable, Sendable {
        var slot: Slot
        var candidates: RankedCandidates
        /// 目前選的動作；沒有候選時為 nil（這一格略過）
        var selected: PlanExercise?
    }

    /// 先決定主項，再依主項決定其他格子（主項是拉的動作時「拉」改成「推」）。
    /// 使用者選過的照用，沒選過的用第一個建議；已經在其他格選了的動作會排除
    static func resolve(answers: PlanAnswers, picks: [Slot: UUID], exercises: [PlanExercise], history: PlanHistory,
                        now: Date = .now) -> [SlotState] {
        let mainSlot = Slot.main(for: answers.dayType)
        var states: [SlotState] = []
        let mainRanked = candidates(for: mainSlot, dayType: answers.dayType, exercises: exercises, history: history,
                                    excluding: Set(picks.filter { $0.key != mainSlot }.values), now: now)
        let main = pick(picks[mainSlot], from: mainRanked)
        states.append(SlotState(slot: mainSlot, candidates: mainRanked, selected: main))

        let slots = Slot.slots(for: answers, mainCategory: main?.category)
        var taken = Set(slots.compactMap { picks[$0] })
        if let main { taken.insert(main.id) }
        for slot in slots.dropFirst() {
            let excluded = taken.subtracting([picks[slot]].compactMap { $0 })
            let ranked = candidates(for: slot, dayType: answers.dayType, exercises: exercises, history: history,
                                    excluding: excluded, main: main, now: now)
            let selected = pick(picks[slot], from: ranked)
            if let selected { taken.insert(selected.id) }
            states.append(SlotState(slot: slot, candidates: ranked, selected: selected))
        }
        return states
    }

    private static func pick(_ id: UUID?, from ranked: RankedCandidates) -> PlanExercise? {
        id.flatMap { id in ranked.all.first { $0.id == id }?.exercise } ?? ranked.items.first?.exercise
    }
}

// MARK: - 主項輪替

/// 每個日型各自的主項輪替：從上次主項的下一個開始照順序排，上次用的排最後；沒有紀錄時從 1 開始。
/// 上次主項是實際用的那一個（手動換過、被 48 小時規則跳過時也一樣），所以下一次從它往下接
nonisolated struct Rotation {
    let slot: Slot
    /// 輪替表，依順序
    let table: [PlanExercise]
    /// 同日型最近一次、主項在輪替表裡的訓練的主項（CHANGE_22 §1：主項是替代的訓練跳過，輪替停在原來的位置）；都沒有時為 nil
    let last: PlanExercise?

    init(slot: Slot, dayType: DayType, exercises: [PlanExercise], history: PlanHistory) {
        self.slot = slot
        let order: (PlanExercise) -> Int? = { slot == .maxEffort ? $0.meRotation : $0.deRotation }
        table = exercises
            .filter { order($0) != nil && (dayType.isLower ? $0.category.isLower : !$0.category.isLower) }
            .sorted { order($0)! < order($1)! }
        let lastID = Self.lastMainID(dayType: dayType, history: history, in: Set(table.map(\.id)))
        last = table.first { $0.id == lastID }
    }

    /// 上次主項：同日型最近一次有主項的訓練中，角色為 ME 主項或 DE 主項的動作；table 有值時只看主項在裡面的訓練
    static func lastMainID(dayType: DayType, history: PlanHistory, in table: Set<UUID>? = nil) -> UUID? {
        for session in history.sessions where session.dayType == dayType {
            if let main = session.items.first(where: { $0.role == .maxEffort || $0.role == .dynamicEffort }),
               table?.contains(main.exerciseID) ?? true {
                return main.exerciseID
            }
        }
        return nil
    }

    var order: [PlanExercise] {
        guard let last, let index = table.firstIndex(of: last) else { return table }
        return Array(table[(index + 1)...] + table[...index])
    }

    var reason: String {
        guard let last else { return "輪替從第 1 個開始" }
        return "輪替的下一個（上次：\(last.name)）"
    }

    /// 主項的建議（CHANGE_18 §2，「下一次」卡、建立菜單、訓練狀態都經過這裡）：照輪替的順序，
    /// 輪到的在 48 小時內有完成組就跳過、改用下一個，下一個也是就再往下；全部都在 48 小時內時，
    /// 最近一次完成組離現在最久的排第一。跳過時原因寫「臥推（速度）昨天練過，換下一個」
    func suggestion(now: Date, calendar: Calendar = .current) -> (order: [PlanExercise], reason: String) {
        let order = self.order
        guard !order.isEmpty else { return (order, reason) }
        guard let index = order.firstIndex(where: { !Recovery.isRecent($0.lastDate, now: now) }) else {
            let oldest = order.enumerated()
                .sorted { ($0.element.lastDate ?? .distantPast, $0.offset) < ($1.element.lastDate ?? .distantPast, $1.offset) }
                .map(\.element)
            return (oldest, "都在 \(Recovery.hours) 小時內練過，選最久沒練的")
        }
        let skipped = order[..<index]
        guard !skipped.isEmpty else { return (Recovery.deferringRecent(order, now: now), reason) }
        let parts = skipped.map { exercise in
            "\(Self.displayName(exercise, slot: slot))\(exercise.lastDate.map { Recovery.whenText($0, now: now, calendar: calendar) } ?? "")練過"
        }
        return (Recovery.deferringRecent(order, now: now), parts.joined(separator: "、") + "，換下一個")
    }

    /// 主項的名稱：DE 速度主項加「（速度）」（同一個槓鈴動作，「下一次」卡和建議原因都用）
    static func displayName(_ exercise: PlanExercise, slot: Slot) -> String {
        Prescription.isSpeed(role: slot.role, tags: exercise.tags) ? "\(exercise.name)（速度）" : exercise.name
    }
}

// MARK: - 建議重量

/// 某一格選定動作的建議：重量、參數、提示（建立菜單的每一格、「下一次」卡的主項和訓練中畫面共用）
nonisolated struct SlotAdvice: Equatable, Sendable {
    var prescription: Prescription
    /// 「建議 32.5 kg（60%）」「上次 60 kg・11/30」「用能做得很快的重量」
    var weightText: String?
    /// DE 速度主項的建議重量（kg）；沒有可以計算的紀錄時為 nil
    var speedWeightKg: Double?

    /// DE 速度主項的建議重量是強度換算表的 60% 那一列（CHANGE_10 §0-5）：基準是換算表預設的「估算 1RM」，
    /// 用這個動作所有角色的紀錄（以前只看 ME 紀錄，角色是 CHANGE_06 才有的，舊紀錄的主項沒有 ME 紀錄）；
    /// 進位用這個動作的每格重量（CHANGE_21 §5-1）。step 為 nil 時讀動作和設定
    static func make(role: Role, exercise: PlanExercise, logs: [ExerciseLog], unit: WeightUnit,
                     step: Double? = nil, now: Date = .now) -> SlotAdvice {
        // ME 主項是新動作時是熟悉日（CHANGE_18 §3）：建立菜單、「下一次」卡、訓練畫面的處方都從這裡來
        let prescription = Prescription.of(role: role, name: exercise.name, tags: exercise.tags,
                                           familiarization: Prescription.isFamiliarization(role: role, logs: logs))
        if Prescription.isSpeed(role: role, tags: exercise.tags) {
            let sessions = logs.map { SessionSets(sessionID: UUID(), date: $0.date, sets: $0.sets) }
            let step = step ?? exercise.weightStep(unit: unit)
            guard let base = IntensityTable.estimatedBase1RMKg(sessions, now: now),
                  let weight = IntensityTable.weightKg(percent: 60, base1RMKg: base, unit: unit, step: step) else {
                return SlotAdvice(prescription: prescription, weightText: "用能做得很快的重量")
            }
            return SlotAdvice(prescription: prescription, weightText: "建議 \(unit.formatWithUnit(kg: weight))（60%）",
                              speedWeightKg: weight)
        }
        guard let last = logs.first(where: { $0.sets.contains(where: \.isCompleted) }) else {
            return SlotAdvice(prescription: prescription)
        }
        // 「上次 25 kg・11/30」「上次 8 下・昨天」「上次 30 分鐘・11/30」（CHANGE_21 §6，寫法是 LastTime）
        let done = last.sets.filter(\.isCompleted)
        let text = LastTime.representative(done, logType: exercise.logType).flatMap {
            LastTime.text($0, date: last.date, logType: exercise.logType, unit: unit, place: .line, now: now)
        }
        return SlotAdvice(prescription: prescription, weightText: text)
    }
}

// MARK: - 從資料庫建立快照

nonisolated extension PlanHistory {
    init(sessions: [WorkoutSession]) {
        self.init(sessions.filter { !$0.isActive }.map { s in
            Session(id: s.id, date: s.startedAt, title: s.title.isEmpty ? "訓練" : s.title, region: s.region, dayType: s.dayType,
                    items: s.orderedItems.compactMap { Item($0) })
        })
    }
}

nonisolated extension PlanHistory.Item {
    /// 只留完成的組；動作已經不在（關聯是 nil）時為 nil。訓練報告也用它（CHANGE_25）
    init?(_ item: SessionExercise) {
        guard let exercise = item.exercise else { return nil }
        self.init(exerciseID: exercise.id, category: exercise.category, tags: exercise.tags, role: item.role,
                  sets: item.completedSets.map(\.values))
    }
}

nonisolated extension PlanExercise {
    /// 不含最近一次完成組的時間：候選要用時由 PlanHistory.withLastDates 填（CHANGE_18 S2，只有一個來源）
    init(_ exercise: Exercise) {
        self.init(id: exercise.id, name: exercise.name, category: exercise.category, tags: exercise.tags,
                  isArchived: exercise.isArchived, lastDate: nil,
                  meRotation: exercise.meRotation, deRotation: exercise.deRotation, logType: exercise.logType,
                  equipment: exercise.equipment, weightStepKg: exercise.weightStepKg, weightStepLbs: exercise.weightStepLbs)
    }
}
