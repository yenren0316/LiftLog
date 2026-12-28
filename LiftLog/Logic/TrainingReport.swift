import Foundation
import SwiftData

// 訓練報告（CHANGE_25）：選一段期間，算出一份報告的值（TrainingReport.make）。卡片和分享的 Markdown 都從這一份值產生，
// 數字不會不一樣。只列事實：不寫評語、不給建議。
// 規則都用現有的函式：天數 TrainingCount、組數和有氧分鐘 PlanHistory、估算 1RM PersonalRecords、輪替表 Rotation、體重 BodyWeightLog。

// MARK: - 區間

/// 報告的一段日子：開始日和結束日都包含在內
nonisolated struct ReportPeriod: Hashable, Sendable {
    /// 開始日 0 點
    let start: Date
    /// 結束日 0 點
    let lastDay: Date
    /// 結束日的隔天 0 點
    let end: Date
    let days: Int

    /// last 早於 first 時當作同一天
    init(from first: Date, through last: Date, calendar: Calendar) {
        start = calendar.startOfDay(for: first)
        lastDay = max(start, calendar.startOfDay(for: last))
        end = calendar.date(byAdding: .day, value: 1, to: lastDay) ?? lastDay
        days = calendar.dateComponents([.day], from: start, to: end).day ?? 1
    }

    var range: Range<Date> { start..<end }

    /// 到今天為止的 N × 7 天（含今天）
    static func weeks(_ count: Int, now: Date, calendar: Calendar) -> ReportPeriod {
        let first = calendar.date(byAdding: .day, value: 1 - count * 7, to: calendar.startOfDay(for: now)) ?? now
        return ReportPeriod(from: first, through: now, calendar: calendar)
    }

    /// 自訂：結束日不晚於今天，開始日不晚於結束日
    static func custom(from first: Date, through last: Date, now: Date, calendar: Calendar) -> ReportPeriod {
        let last = min(last, now)
        return ReportPeriod(from: min(first, last), through: last, calendar: calendar)
    }

    /// 前一段：緊接在前面、天數相同
    func previous(calendar: Calendar) -> ReportPeriod {
        let last = calendar.date(byAdding: .day, value: -1, to: start) ?? start
        let first = calendar.date(byAdding: .day, value: -days, to: start) ?? start
        return ReportPeriod(from: first, through: last, calendar: calendar)
    }
}

/// 報告畫面的四種區間
nonisolated enum ReportRange: String, CaseIterable, Identifiable, Sendable {
    case twoWeeks, fourWeeks, eightWeeks, custom

    /// 上次選的區間、上次的自訂日期（「2026-11-30,2026-12-27」）：畫面的記憶，不是設定，不進備份（SettingsSnapshot）
    static let storageKey = "report.range"
    static let customKey = "report.customPeriod"

    var id: String { rawValue }

    /// 自訂為 nil
    var weeks: Int? {
        switch self {
        case .twoWeeks: 2
        case .fourWeeks: 4
        case .eightWeeks: 8
        case .custom: nil
        }
    }

    var title: String { weeks.map { "\($0) 週" } ?? "自訂" }

    /// custom：記住的自訂日期；沒有或讀不懂時從最近 4 週開始
    func period(custom: String, now: Date, calendar: Calendar) -> ReportPeriod {
        if let weeks { return .weeks(weeks, now: now, calendar: calendar) }
        let days = custom.split(separator: ",").compactMap { ReportDate.parse(String($0), calendar: calendar) }
        guard days.count == 2 else { return .weeks(4, now: now, calendar: calendar) }
        return .custom(from: days[0], through: days[1], now: now, calendar: calendar)
    }
}

/// 報告的日期文字。日曆一律用 ReportDate.calendar：手機設定成民國曆或佛曆時，檔名和日期還是西元
nonisolated enum ReportDate {
    static func calendar(_ base: Calendar = .current) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = base.timeZone
        return calendar
    }

    /// 「2026-12-27」
    static func iso(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// 「15:51」
    static func time(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    static func parse(_ text: String, calendar: Calendar) -> Date? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func weekday(_ date: Date, calendar: Calendar) -> String {
        ["日", "一", "二", "三", "四", "五", "六"][calendar.component(.weekday, from: date) - 1]
    }
}

// MARK: - 報告

nonisolated struct TrainingReport: Sendable, Equatable {
    static let formatVersion = 1

    /// 報告用到的設定
    struct Settings: Hashable, Sendable {
        var unit: WeightUnit
        /// 每週目標幾天（WeeklyGoal.goal）
        var weeklyGoal: Int
        /// 「只有有氧的訓練也算」
        var cardioOnlyCounts: Bool
    }

    /// 一段期間的訓練量
    struct Volume: Sendable, Equatable {
        /// 算進次數的天數（TrainingCount）
        var trainingDays: Int
        /// 每個分類完成的組數（PlanHistory.setCount：不含熱身）；不含有氧
        var categories: [ExerciseCategory: Int]
        var cardioMinutes: Double

        var sets: Int { categories.values.reduce(0, +) }
    }

    /// 區間內的體重：每天一筆（BodyWeightLog.perDay）
    struct BodyWeightChange: Sendable, Equatable {
        var first: BodyWeightLog.Entry
        var last: BodyWeightLog.Entry
        var count: Int
    }

    struct Estimate: Sendable, Equatable {
        var kg: Double
        var date: Date
    }

    /// 區間內以 ME 主項或 DE 主項做過的動作
    struct MainLift: Sendable, Equatable, Identifiable {
        var id: UUID
        var name: String
        /// 區間開始的那一刻的估算 1RM；沒有為 nil
        var before: Estimate?
        /// 區間內最好的估算 1RM；沒有可以計算的組、或只做過 DE 時為 nil
        var within: Estimate?
        /// 以 ME 主項、DE 主項做過的訓練次數
        var maxEffort = 0
        var dynamicEffort = 0

        /// DE 用 60% 左右的重量，換算成 1RM 會偏低，不能拿來和區間前比
        var isDynamicOnly: Bool { maxEffort == 0 }
    }

    struct Entry: Sendable, Equatable {
        var name: String
        var role: Role
        var logType: LogType
        var equipment: Equipment
        /// 已完成的組
        var sets: [SetValues]
        /// 前後兩組打勾的時間差；不能算時是空的（TrainingReport.intervals）
        var intervals: [TimeInterval]
        var note: String
    }

    struct Session: Sendable, Equatable {
        var date: Date
        /// 有日型時是日型，沒有時是訓練名稱
        var title: String
        /// 沒有時間資料的舊紀錄為 nil
        var minutes: Int?
        var note: String
        var entries: [Entry]
    }

    var period: ReportPeriod
    var exportedAt: Date
    var settings: Settings
    /// 日期文字用的日曆（西元、和區間同一個時區）
    var calendar: Calendar

    var current: Volume
    var previous: Volume
    /// 每週目標 × 天數 ÷ 7，四捨五入
    var targetDays: Int
    /// 四種日型各幾次；沒有日型的訓練在 otherSessions
    var dayTypes: [DayType: Int]
    var otherSessions: Int
    /// 區間內沒有體重時為 nil
    var bodyWeight: BodyWeightChange?
    /// 下肢在前、上肢在後，各自依輪替的順序
    var mainLifts: [MainLift]
    /// 由舊到新
    var sessions: [Session]
    /// 主項輪替表（動作名稱）；空的不列
    var rotations: [DayType: [String]]
    /// 最後一次各日型（到匯出的時候為止，不限區間）
    var lastDates: [DayType: Date]

    /// 這段時間沒有訓練
    var isEmpty: Bool { sessions.isEmpty }
}

// MARK: - 輸入

nonisolated extension TrainingReport {
    /// 報告要用的全部紀錄。換區間時重複使用，只有資料改變才重讀
    struct Source: Sendable {
        struct Entry: Sendable {
            var item: PlanHistory.Item
            var note = ""
        }

        struct Session: Sendable {
            var id = UUID()
            var start: Date
            var end: Date?
            var hasTime = true
            var title = ""
            var note = ""
            var dayType: DayType?
            var entries: [Entry]
        }

        /// 由舊到新；沒有任何完成組的訓練不列入
        let sessions: [Session]
        /// 全部動作（含封存）
        let exercises: [PlanExercise]
        let bodyWeights: [BodyWeightLog.Entry]
        /// 同樣的訓練，給現有的統計函式用
        let history: PlanHistory

        init(sessions: [Session], exercises: [PlanExercise], bodyWeights: [BodyWeightLog.Entry] = []) {
            self.sessions = sessions
                .filter { $0.entries.contains { !$0.item.sets.isEmpty } }
                .sorted { $0.start < $1.start }
            self.exercises = exercises
            self.bodyWeights = bodyWeights
            history = PlanHistory(self.sessions.map {
                PlanHistory.Session(id: $0.id, date: $0.start, title: $0.title, dayType: $0.dayType, items: $0.entries.map(\.item))
            })
        }
    }
}

// MARK: - 計算

nonisolated extension TrainingReport {
    static func make(_ source: Source, period: ReportPeriod, settings: Settings, now: Date, calendar: Calendar) -> TrainingReport {
        let history = source.history
        let countedDays = TrainingCount.days(history.sessions, cardioOnlyCounts: settings.cardioOnlyCounts, calendar: calendar)
        func volume(_ range: Range<Date>) -> Volume {
            var categories: [ExerciseCategory: Int] = [:]
            for category in ExerciseCategory.allCases where category != .cardio {
                categories[category] = history.setCount(in: range) { $0.category == category }
            }
            return Volume(trainingDays: TrainingCount.count(in: range, days: countedDays), categories: categories,
                          cardioMinutes: history.cardioMinutes(in: range))
        }

        let exercises = Dictionary(source.exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let sessions = source.sessions.filter { period.range.contains($0.start) }
        let target = Double(settings.weeklyGoal * period.days) / 7
        let weights = BodyWeightLog.perDay(source.bodyWeights.filter { period.range.contains($0.date) }, calendar: calendar)
        let available = source.exercises.filter { !$0.isArchived }

        var rotations: [DayType: [String]] = [:]
        var lastDates: [DayType: Date] = [:]
        for dayType in DayType.allCases {
            let table = Rotation(slot: .main(for: dayType), dayType: dayType, exercises: available, history: history).table
            if !table.isEmpty { rotations[dayType] = table.map(\.name) }
            lastDates[dayType] = TrainingStatus.lastSession(of: dayType, in: history)?.date
        }

        return TrainingReport(
            period: period, exportedAt: now, settings: settings, calendar: calendar,
            current: volume(period.range),
            previous: volume(period.previous(calendar: calendar).range),
            targetDays: Int(target.rounded()),
            dayTypes: Dictionary(grouping: sessions.compactMap(\.dayType), by: { $0 }).mapValues(\.count),
            otherSessions: sessions.filter { $0.dayType == nil }.count,
            bodyWeight: weights.first.flatMap { first in
                weights.last.map { BodyWeightChange(first: first, last: $0, count: weights.count) }
            },
            mainLifts: mainLifts(sessions, exercises: exercises, history: history, period: period, calendar: calendar),
            sessions: sessions.map { Session($0, exercises: exercises) },
            rotations: rotations, lastDates: lastDates
        )
    }

    /// 區間前：把「現在」當成區間開始的那一刻，照 PersonalRecords.estimated1RM 的規則（近 90 天，沒有就取全期）。
    /// 區間內：同一個函式、只給區間內的紀錄；「現在」也是區間開始，所以整段都在 90 天的範圍裡，取到的是整段最好的
    private static func mainLifts(_ sessions: [Source.Session], exercises: [UUID: PlanExercise], history: PlanHistory,
                                  period: ReportPeriod, calendar: Calendar) -> [MainLift] {
        func count(_ role: Role) -> [UUID: Int] {
            var result: [UUID: Int] = [:]
            for session in sessions {
                let items = session.entries.map(\.item).filter { $0.role == role && !$0.sets.isEmpty }
                for id in Set(items.map(\.exerciseID)) { result[id, default: 0] += 1 }
            }
            return result
        }
        let maxEffort = count(.maxEffort), dynamicEffort = count(.dynamicEffort)

        func estimate(_ logs: [ExerciseLog]) -> Estimate? {
            let sets = logs.map { SessionSets(sessionID: UUID(), date: $0.date, sets: $0.sets) }
            let best = PersonalRecords.estimated1RM(sets, now: period.start, calendar: calendar)
            return best.map { Estimate(kg: $0.record.value, date: $0.record.date) }
        }

        // 沒有排進輪替表的（替代的主項）排在最後
        func order(_ e: PlanExercise) -> (Int, Int, Int, String) {
            (e.category.isLower ? 0 : 1, e.meRotation ?? .max, e.deRotation ?? .max, e.name)
        }
        return Set(maxEffort.keys).union(dynamicEffort.keys)
            .compactMap { exercises[$0] }
            .sorted { order($0) < order($1) }
            .map { exercise in
                var lift = MainLift(id: exercise.id, name: exercise.name,
                                    maxEffort: maxEffort[exercise.id] ?? 0, dynamicEffort: dynamicEffort[exercise.id] ?? 0)
                // 估算 1RM 只有重量型的動作有（和動作詳情的個人紀錄、新紀錄一樣）
                guard exercise.logType == .weight else { return lift }
                let logs = history.logs(for: exercise.id)
                lift.before = estimate(logs.filter { $0.date < period.start })
                if !lift.isDynamicOnly { lift.within = estimate(logs.filter { period.range.contains($0.date) }) }
                return lift
            }
    }

    /// 組完成間隔：同一個動作前後兩組 completedAt 的差（包含做組的時間）。沒有時間資料的舊紀錄、不到兩組、任何一組缺時間、
    /// 任何一個差值小於等於 0 時不列。補登和事後補打勾的組，完成時間記成訓練的結束時間（WorkoutActions），不是真的打勾的時間，
    /// 所以有任何一組在結束時間也不列
    static func intervals(_ sets: [SetValues], end: Date?, hasTime: Bool) -> [TimeInterval] {
        let times = sets.compactMap(\.completedAt)
        guard hasTime, times.count == sets.count, times.count >= 2 else { return [] }
        if let end, times.contains(where: { $0 >= end }) { return [] }
        let gaps = zip(times.dropFirst(), times).map { $0.timeIntervalSince($1) }
        return gaps.allSatisfy { $0 > 0 } ? gaps : []
    }
}

private nonisolated extension TrainingReport.Session {
    init(_ session: TrainingReport.Source.Session, exercises: [UUID: PlanExercise]) {
        date = session.start
        title = session.dayType?.title ?? (session.title.isEmpty ? "訓練" : session.title)
        let length = session.hasTime ? session.end?.timeIntervalSince(session.start) : nil
        minutes = length.map { Int(($0 / 60).rounded()) }
        note = session.note
        entries = session.entries.compactMap { entry in
            guard !entry.item.sets.isEmpty, let exercise = exercises[entry.item.exerciseID] else { return nil }
            return TrainingReport.Entry(
                name: exercise.name, role: entry.item.role, logType: exercise.logType, equipment: exercise.equipment,
                sets: entry.item.sets,
                intervals: TrainingReport.intervals(entry.item.sets, end: session.end, hasTime: session.hasTime),
                note: entry.note)
        }
    }
}

// MARK: - 文字（卡片和 Markdown 共用）

nonisolated extension TrainingReport {
    /// 不含單位：「104.5」
    func weight(_ kg: Double) -> String { settings.unit.format(kg: kg) }

    /// 「12/22」；和區間結束日不同年時加上年份「2025/12/22」
    func shortDate(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        let day = "\(c.month ?? 0)/\(c.day ?? 0)"
        return c.year == calendar.component(.year, from: period.lastDay) ? day : "\(c.year ?? 0)/\(day)"
    }

    /// 最後一筆減第一筆：「−0.4」「+0.5」「0」；少於兩筆時為 nil。用畫面上的兩個數字相減，和「72.4 → 72.0」對得起來
    var bodyWeightDelta: String? {
        guard let bodyWeight, bodyWeight.count >= 2 else { return nil }
        let unit = settings.unit
        func shown(_ entry: BodyWeightLog.Entry) -> Double { unit.displayRounded(unit.fromKg(entry.kg)) }
        let delta = unit.displayRounded(shown(bodyWeight.last) - shown(bodyWeight.first))
        if delta == 0 { return "0" }
        return (delta > 0 ? "+" : "−") + Units.number(abs(delta))
    }

    /// 只列區間內以 ME 主項做過的動作（卡片用）
    var maxEffortLifts: [MainLift] { mainLifts.filter { !$0.isDynamicOnly } }
}

// MARK: - Markdown

nonisolated extension TrainingReport {
    /// 分享的檔案。內文先組好；「想說的」在打字時一直變，最後才放進去
    struct Markdown: Sendable, Equatable {
        /// 「LiftLog_2026-11-30_2026-12-27.md」
        var fileName: String
        fileprivate var header: String
        fileprivate var sections: [String]

        /// message：「想跟 Claude 說的」，照原樣放；沒填時整段不寫
        func text(message: String = "") -> String {
            let said = TrainingReport.isBlank(message) ? [] : ["## 想說的\n" + message]
            return ([header] + said + sections).joined(separator: "\n\n") + "\n"
        }
    }

    func markdown() -> Markdown {
        let first = ReportDate.iso(period.start, calendar: calendar), last = ReportDate.iso(period.lastDay, calendar: calendar)
        let header = [
            "# LiftLog 訓練報告",
            "區間：\(first)～\(last)（\(period.days) 天）",
            "匯出：\(ReportDate.iso(exportedAt, calendar: calendar)) \(ReportDate.time(exportedAt, calendar: calendar))",
            "單位：\(settings.unit.symbol)",
            "寫法：啞鈴和壺鈴是單顆的重量，單邊動作的次數是單邊；「輔助 20×5」是輔助 20 做 5 下，「+10×12」是自重再加 10；"
                + "「？」是沒有記錄；「組完成間隔」是前後兩組打勾的時間差，包含做組的時間",
            "格式版本：\(Self.formatVersion)",
        ]
        let sections = [summarySection, mainLiftSection, categorySection, sessionSection, settingsSection]
        return Markdown(fileName: "LiftLog_\(first)_\(last).md", header: header.joined(separator: "\n"),
                        sections: sections.filter { !$0.isEmpty }.map { $0.joined(separator: "\n") })
    }

    private var summarySection: [String] {
        var lines = [
            "## 摘要",
            "- 訓練天數：\(current.trainingDays)（目標 \(targetDays)，每週 \(settings.weeklyGoal) 天）；"
                + "前一段 \(period.days) 天：\(previous.trainingDays)",
            "- 完成組數：\(current.sets)（不含熱身和有氧）；前一段：\(previous.sets)",
        ]
        if current.cardioMinutes > 0 || previous.cardioMinutes > 0 {
            lines.append("- 有氧：\(Units.number(current.cardioMinutes)) 分鐘；前一段：\(Units.number(previous.cardioMinutes)) 分鐘")
        }
        let counts = DayType.allCases.map { "\($0.title) \(dayTypes[$0] ?? 0)" } + ["其他 \(otherSessions)"]
        lines.append("- 日型次數：" + counts.joined(separator: "、"))
        if let bodyWeight {
            let first = bodyWeight.first, last = bodyWeight.last
            lines.append(bodyWeight.count == 1
                ? "- 體重：\(weight(last.kg))（\(shortDate(last.date))，共 1 筆）"
                : "- 體重：\(weight(first.kg)) → \(weight(last.kg))"
                    + "（\(shortDate(first.date)) → \(shortDate(last.date))，共 \(bodyWeight.count) 筆）")
        }
        return lines
    }

    private var mainLiftSection: [String] {
        guard !mainLifts.isEmpty else { return [] }
        func text(_ estimate: Estimate?) -> String {
            estimate.map { "\(weight($0.kg))（\(shortDate($0.date))）" } ?? "—"
        }
        return ["## 主項估算 1RM",
                "| 動作 | 區間前（日期） | 區間內（日期） | ME 次數 | DE 次數 |",
                "|---|---|---|---|---|"]
            + mainLifts.map { lift in
                // 名稱裡的「|」會把表格切開
                let name = lift.name.replacingOccurrences(of: "|", with: "\\|")
                let within = lift.isDynamicOnly ? "只做過 DE" : text(lift.within)
                return "| \(name) | \(text(lift.before)) | \(within) | \(lift.maxEffort) | \(lift.dynamicEffort) |"
            }
    }

    private var categorySection: [String] {
        guard current.sets > 0 || previous.sets > 0 else { return [] }
        return ["## 各分類組數", "| 分類 | 區間 | 前一段 |", "|---|---|---|"]
            + ExerciseCategory.allCases.filter { $0 != .cardio }.map {
                "| \($0.title) | \(current.categories[$0] ?? 0) | \(previous.categories[$0] ?? 0) |"
            }
    }

    private var sessionSection: [String] {
        guard !sessions.isEmpty else { return [] }
        return ["## 訓練紀錄", sessions.map { lines(of: $0).joined(separator: "\n") }.joined(separator: "\n\n")]
    }

    private func lines(of session: Session) -> [String] {
        let day = "\(ReportDate.iso(session.date, calendar: calendar))（\(ReportDate.weekday(session.date, calendar: calendar))）"
        var lines = ["### \(day)\(session.title)" + (session.minutes.map { "・\($0) 分鐘" } ?? "")]
        if !Self.isBlank(session.note) { lines.append("備註：\(session.note)") }
        for entry in session.entries {
            lines.append("- \(entry.name)｜\(entry.role.title)")
            lines.append("  - " + setsText(entry))
            if !entry.intervals.isEmpty {
                lines.append("  - 組完成間隔：" + entry.intervals.map { WorkoutSession.format(duration: $0) }.joined(separator: ", "))
            }
            if !Self.isBlank(entry.note) {
                // 換行後的字縮排，才會留在同一個項目裡
                lines.append("  - 備註：" + entry.note.replacingOccurrences(of: "\n", with: "\n    "))
            }
        }
        return lines
    }

    /// 「熱身 60×5, 80×3；正式 90×3, 95×3；MAX 100×1」：依順序，連續同一種的組寫在一起。有氧只寫數值
    private func setsText(_ entry: Entry) -> String {
        func text(_ set: SetValues) -> String {
            SetFormat.listed(set, logType: entry.logType, equipment: entry.equipment, unit: settings.unit)
        }
        if entry.logType == .cardio { return entry.sets.map(text).joined(separator: "；") }
        var groups: [(kind: SetKind, sets: [String])] = []
        for set in entry.sets {
            if groups.last?.kind != set.kind { groups.append((set.kind, [])) }
            groups[groups.count - 1].sets.append(text(set))
        }
        return groups.map { "\($0.kind.title) " + $0.sets.joined(separator: ", ") }.joined(separator: "；")
    }

    private var settingsSection: [String] {
        var lines = ["## 系統設定"]
        if !rotations.isEmpty {
            lines.append("- 主項輪替")
            for dayType in DayType.allCases {
                guard let names = rotations[dayType] else { continue }
                lines.append("  - \(dayType.title)：" + names.joined(separator: " → "))
            }
        }
        lines.append("- 每週目標：\(settings.weeklyGoal) 天；只有有氧的訓練也算：\(settings.cardioOnlyCounts ? "是" : "否")")
        if !lastDates.isEmpty {
            let dates = DayType.allCases.map { "\($0.title) \(lastDates[$0].map(shortDate) ?? "沒有紀錄")" }
            lines.append("- 最後一次各日型：" + dates.joined(separator: "、"))
        }
        return lines
    }

    fileprivate static func isBlank(_ text: String) -> Bool {
        text.allSatisfy(\.isWhitespace)
    }
}

// MARK: - 背景讀取和寫檔

nonisolated extension TrainingReport.Source {
    /// 在背景用自己的 ModelContext 讀一次。全部的訓練都要讀（區間前的估算 1RM 可能取全期），
    /// 主執行緒讀完要零點幾秒，畫面會頓
    @concurrent
    static func load(from container: ModelContainer) async throws -> TrainingReport.Source {
        let context = ModelContext(container)
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.endedAt != nil }))
        let exercises = try context.fetch(FetchDescriptor<Exercise>())
        let weights = try context.fetch(FetchDescriptor<BodyWeight>())
        return TrainingReport.Source(
            sessions: sessions.map { s in
                Session(id: s.id, start: s.startedAt, end: s.endedAt, hasTime: s.hasTime, title: s.title, note: s.note,
                        dayType: s.dayType, entries: s.orderedItems.compactMap { item in
                    PlanHistory.Item(item).map { Entry(item: $0, note: item.note) }
                })
            },
            exercises: exercises.map { PlanExercise($0) },
            bodyWeights: weights.map { BodyWeightLog.Entry(date: $0.date, kg: $0.kg) })
    }
}

nonisolated extension TrainingReport {
    /// 在背景算好報告和 Markdown
    @concurrent
    static func prepare(_ source: Source, period: ReportPeriod, settings: Settings, now: Date,
                        calendar: Calendar) async -> (report: TrainingReport, markdown: Markdown) {
        let report = make(source, period: period, settings: settings, now: now, calendar: calendar)
        return (report, report.markdown())
    }
}

/// 分享用的檔案（系統分享給的是實體的 .md 檔，和 JSON 匯出一樣）。用 actor 一次只寫一個：打字時每次改變都會重寫，
/// 舊的已經取消就不寫，最後留下的一定是最新的內容
actor TrainingReportFile {
    static let shared = TrainingReportFile()

    private let folder = FileManager.default.temporaryDirectory.appending(path: "TrainingReport", directoryHint: .isDirectory)

    func write(_ markdown: TrainingReport.Markdown, message: String) throws -> URL {
        try Task.checkCancellation()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: markdown.fileName, directoryHint: .notDirectory)
        try Data(markdown.text(message: message).utf8).write(to: url, options: .atomic)
        return url
    }

    /// 刪掉上次留下的檔案（裡面可能有「想說的」，只在畫面開著時保留）。打開報告時呼叫，不在關閉時刪：可能還在傳
    func removeAll() {
        try? FileManager.default.removeItem(at: folder)
    }
}
