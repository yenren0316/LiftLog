import Foundation
import SwiftData
import UIKit

/// 「近 30 天」的口徑（CHANGE_07 B-1）：今天往前推 30 個日曆日（含今天），只算已結束的訓練。全 App 共用
nonisolated enum RecentWindow {
    static let days = 30

    static func start(now: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: now)) ?? now
    }

    static func contains(_ date: Date, now: Date, calendar: Calendar = .current) -> Bool {
        guard let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return false }
        return date >= start(now: now, calendar: calendar) && date < end
    }
}

/// 畫面要用的統計，存檔時算一次（StatsCache），畫面只讀（CHANGE_07 B-1）
nonisolated struct StatsSnapshot: Sendable {
    struct ExerciseStat: Sendable, Equatable {
        /// 最近一次完成組的時間（已結束的訓練；PlanHistory.lastCompletedDates，和建立菜單的「最久沒做」同一個來源）
        var lastDate: Date?
        /// 有完成組的訓練次數
        var sessionCount = 0
        /// 上一次的已完成組（精簡紀錄用）
        var lastSets: [SetValues] = []
    }

    /// 主項的估算 1RM 趨勢
    struct MainLiftTrend: Sendable, Equatable {
        /// 估算 1RM（近 90 天最好的一次）；90 天內沒有紀錄為 nil（卡片不列）
        var current: Double?
        /// 4 週前那時候的估算 1RM（同一個函式，90 天內沒有就取全期），用來比較
        var fourWeeksAgo: Double?
        /// 近 12 週每週最好的估算 1RM，由舊到新；那週沒練為 nil
        var weekly: [Double?] = []

        var change: Double? {
            guard let current, let fourWeeksAgo else { return nil }
            return current - fourWeeksAgo
        }
    }

    struct Balance: Sendable, Equatable {
        var push = 0
        var pull = 0
        var unilateralSessions = 0
        var explosiveSessions = 0
    }

    /// 計算時的「現在」：畫面的「N 天前」「今天」都用它，和快照裡的本週、近 30 天同一個時間點（CHANGE_11 §2）
    var now = Date.now
    var exercises: [UUID: ExerciseStat] = [:]
    /// 近 30 天各分類完成的組數（不含熱身）：歷程統計的平衡卡（CHANGE_13 §2-4）
    var recentSets: [ExerciseCategory: Int] = [:]
    /// 每天（0 點）有完成組的已結束訓練的部位，同一天多次訓練合併：「本週」卡的圓點（CHANGE_13 §2-2）
    var dayRegions: [Date: DayRegion] = [:]
    /// 每個分類最近一次完成組的日期（任何動作，含封存）；沒練過的分類沒有值
    var categoryLastDates: [ExerciseCategory: Date] = [:]
    /// 「本週」卡最下面的提醒：很久沒練的分類（WeekCard.reminder）
    var weekReminder: WeekCard.Reminder?
    /// 動作庫沒有可用動作時，「今天」直接引導到動作庫（CHANGE_23 §1）。
    var hasAvailableExercises = false
    var nextPlan = PlanAnswers(dayType: .meLower, count: PlanDefaults.count(for: .meLower), cardio: false)
    /// 主項格的第一個建議和它的歷次紀錄：「下一次」卡的主項和建議重量（和建立菜單同一個 SlotAdvice）
    var suggestedMain: PlanExercise?
    var suggestedMainLogs: [ExerciseLog] = []
    /// 下一個「滿 48 小時」的時間（CHANGE_18 §2）：到了之後主項的建議可能會變，StatsCache 在這個時間重算；沒有為 nil
    var recoveryBoundary: Date?
    /// 「下一次」卡（CHANGE_20 §1）：主項建議的原因、照建議開始時的動作（不含有氧），和建立菜單打開時的格子同一個函式
    var nextReason: String?
    var nextSequence: [String] = []
    /// 只顯示能排進菜單的動作，打開菜單時仍用 nextPlan 的原始預設值。
    var nextHasCardio = false
    var mainLifts: [UUID: MainLiftTrend] = [:]
    var balance = Balance()
    /// 近 12 週每週跑步機的分鐘數，由舊到新
    var weeklyCardioMinutes: [Double] = []
    /// 算進次數的日子和那天的部位（TrainingCount.days，CHANGE_09 §2）
    var countedDays: [Date: DayRegion] = [:]
    /// 每週（週一）算進次數的天數：每週目標、日曆達標的小點
    var weekCounts: [Date: Int] = [:]
    /// 每週目標的預設值（使用者沒設定過時用，CHANGE_09 §1）
    var automaticWeeklyGoal = WeeklyGoal.fallback
    /// 「訓練狀態」浮窗：本週、上週同期、輪替狀態（CHANGE_10 §3）
    var trainingStatus = TrainingStatus()
    /// 訓練頻率卡：近 12 週、近 12 個月，依部位分開（CHANGE_08 §3）；以天為單位（CHANGE_09 §4），平均只算過完的週或月（§0-2）
    var frequencyWeeks = TrainingFrequency.Series()
    var frequencyMonths = TrainingFrequency.Series()

    static let empty = StatsSnapshot()

    /// 有沒有任何完成組的紀錄（已結束的訓練，不限 30 天）：沒有時平衡卡只寫「還沒有紀錄」（CHANGE_14 §5）
    var hasCompletedSets: Bool { !exercises.isEmpty }

    static let trendWeeks = 12

    /// exercises：全部動作（含封存）；lastDate 不需要先算好。cardioOnlyCounts：「只有有氧的訓練也算」（每週目標的設定）
    static func make(history: PlanHistory, exercises: [PlanExercise], now: Date = .now,
                     calendar: Calendar = .current, cardioOnlyCounts: Bool = false) -> StatsSnapshot {
        var snapshot = StatsSnapshot()
        snapshot.now = now
        let today = calendar.startOfDay(for: now)
        // 週一開始的週（和今天的日曆、每週目標一致）
        let weekCalendar = TrainingCount.weekCalendar(calendar)

        // 每個動作：最後日期、次數、上一次的組；每個分類最近一次完成組的日期（history 由新到舊）
        var regionsByDay: [Date: [DayRegion]] = [:]
        for session in history.sessions {
            if let region = DayRegion.of(session) {
                regionsByDay[calendar.startOfDay(for: session.date), default: []].append(region)
            }
            for item in session.items where item.sets.contains(where: \.isCompleted) {
                var stat = snapshot.exercises[item.exerciseID] ?? ExerciseStat()
                if stat.sessionCount == 0 {
                    stat.lastDate = history.lastCompletedDates[item.exerciseID]
                    stat.lastSets = item.sets
                }
                stat.sessionCount += 1
                snapshot.exercises[item.exerciseID] = stat
                if snapshot.categoryLastDates[item.category] == nil { snapshot.categoryLastDates[item.category] = session.date }
            }
        }
        snapshot.dayRegions = regionsByDay.compactMapValues(DayRegion.merged)
        snapshot.weekReminder = WeekCard.reminder(lastDates: snapshot.categoryLastDates, now: now, calendar: calendar)

        // 近 30 天
        let recent = PlanHistory(history.sessions.filter { RecentWindow.contains($0.date, now: now, calendar: calendar) })
        for category in ExerciseCategory.allCases {
            snapshot.recentSets[category] = recent.setCount(within: now) { $0.category == category }
        }
        let pushCategories: Set<ExerciseCategory> = [.horizontalPush, .verticalPush]
        let pullCategories: Set<ExerciseCategory> = [.horizontalPull, .verticalPull]
        snapshot.balance = Balance(
            push: recent.setCount(within: now) { pushCategories.contains($0.category) },
            pull: recent.setCount(within: now) { pullCategories.contains($0.category) },
            unilateralSessions: recent.sessionCount(within: now) { $0.tags.contains(.unilateral) },
            explosiveSessions: recent.sessionCount(within: now) { $0.tags.contains(.explosive) }
        )

        // 下一次：建立菜單的預設答案和主項格的第一個建議（最近一次完成組的時間和建立菜單同一個函式填）
        let planExercises = history.withLastDates(exercises)
        snapshot.recoveryBoundary = Recovery.nextBoundary(history.lastCompletedDates.values, now: now)
        snapshot.nextPlan = PlanDefaults.answers(history)
        snapshot.hasAvailableExercises = exercises.contains { !$0.isArchived }
        let states = PlanRanking.resolve(answers: snapshot.nextPlan, picks: [:], exercises: planExercises, history: history, now: now)
        // resolve 第一格就是建議主項，不需要再把候選排一次。
        snapshot.suggestedMain = states.first?.selected
        snapshot.suggestedMainLogs = snapshot.suggestedMain.map { history.logs(for: $0.id) } ?? []
        snapshot.nextHasCardio = states.contains { $0.slot == .cardio && $0.selected != nil }
        snapshot.nextReason = states.first?.selected == nil ? nil : states.first?.candidates.reason
        snapshot.nextSequence = states.filter { $0.slot != .cardio }.compactMap { $0.selected?.name }

        // 訓練次數：全 App 同一套規則（以天為單位、只有有氧的處理），頻率卡的長條、每週目標都從這裡算
        snapshot.countedDays = TrainingCount.days(history.sessions, cardioOnlyCounts: cardioOnlyCounts, calendar: calendar)
        snapshot.weekCounts = TrainingCount.weeks(snapshot.countedDays, calendar: weekCalendar)
        snapshot.automaticWeeklyGoal = WeeklyGoal.automatic(weeks: snapshot.weekCounts, now: now, calendar: weekCalendar)
        let counted = snapshot.countedDays.map { (date: $0.key, region: $0.value) }
        snapshot.frequencyWeeks = TrainingFrequency.series(counted, period: .week, now: now, calendar: weekCalendar)
        snapshot.frequencyMonths = TrainingFrequency.series(counted, period: .month, now: now, calendar: weekCalendar)

        // 每週：近 12 週（含本週）
        let weeks = (0..<trendWeeks).reversed().compactMap { back -> DateInterval? in
            guard let day = weekCalendar.date(byAdding: .weekOfYear, value: -back, to: today) else { return nil }
            return weekCalendar.dateInterval(of: .weekOfYear, for: day)
        }
        snapshot.weeklyCardioMinutes = weeks.map { history.cardioMinutes(in: $0.start..<$0.end) }

        // 訓練狀態：天數、組數、有氧分鐘、下次主項都用上面同一套函式
        snapshot.trainingStatus = TrainingStatus.make(history: history, exercises: planExercises, countedDays: snapshot.countedDays,
                                                      nextDayType: snapshot.nextPlan.dayType, now: now, calendar: calendar)

        // 主項：估算 1RM（全 App 只有這一種，CHANGE_11 §3：PersonalRecords.estimated1RM，強度換算表和 DE 建議重量同一個）、
        // 4 週前那時候的估算 1RM、近 12 週每週最好的
        let fourWeeksAgo = calendar.date(byAdding: .day, value: -28, to: now) ?? now
        for exercise in exercises where exercise.has(.main) && !exercise.isArchived {
            let logs = history.logs(for: exercise.id)
            let sessions = logs.map { SessionSets(sessionID: UUID(), date: $0.date, sets: $0.sets) }
            let current = PersonalRecords.estimated1RM(sessions.filter { $0.date <= now }, now: now, calendar: calendar)
            let before = PersonalRecords.estimated1RM(sessions.filter { $0.date < fourWeeksAgo }, now: fourWeeksAgo, calendar: calendar)
            let points = logs.flatMap { log in
                log.sets.filter(PersonalRecords.countsForEstimate).map {
                    (date: log.date, value: PersonalRecords.epley(weight: $0.weightKg!, reps: $0.reps!))
                }
            }
            func best(from start: Date, to end: Date) -> Double? {
                points.filter { $0.date >= start && $0.date < end }.map(\.value).filter { $0 > 0 }.max()
            }
            snapshot.mainLifts[exercise.id] = MainLiftTrend(
                // 卡片只列 90 天內有紀錄的主項：90 天內沒有時（估算 1RM 取全期）不列
                current: current.flatMap { $0.isAllTime ? nil : $0.record.value },
                fourWeeksAgo: before?.record.value,
                weekly: weeks.map { best(from: $0.start, to: $0.end) }
            )
        }
        return snapshot
    }
}

/// 統計快取：App 啟動時和每次存檔後（合併成一次）重新計算，畫面只讀 snapshot。
/// 日期改變時也重算（CHANGE_11 §2）：回到前景而且日期不同、App 開著時跨過午夜、時區或系統時間改變。
/// 某個動作滿 48 小時的時間到了也重算（CHANGE_18 §2：「下一次」卡的主項才會和建立菜單一樣）：App 開著時排一次，回到前景時檢查
@Observable
final class StatsCache {
    static let shared = StatsCache()

    private(set) var snapshot = StatsSnapshot.empty
    /// 上次計算的時間；nil 表示還沒算過
    @ObservationIgnored private(set) var computedAt: Date?
    /// 測試用：固定日曆（時區）；平常每次取 Calendar.current，時區改變後馬上用新的
    @ObservationIgnored var fixedCalendar: Calendar?
    @ObservationIgnored private var context: ModelContext?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var boundary: Task<Void, Never>?

    private var calendar: Calendar { fixedCalendar ?? .current }

    func start(context: ModelContext, now: Date = AppClock.now) {
        self.context = context
        recompute(now: now)
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                // 只改了進行中訓練還沒完成的組的值：統計不會變（CHANGE_21 §5-3）
                guard !WorkoutActions.isSavingDraftValues else { return }
                self?.scheduleRecompute()
            }
        })
        let timeChanges: [(Notification.Name, StatsRefresh.Trigger)] = [
            (.NSCalendarDayChanged, .dayChanged),
            (UIApplication.significantTimeChangeNotification, .timeChanged),
            (.NSSystemTimeZoneDidChange, .timeChanged),
            (.NSSystemClockDidChange, .timeChanged),
        ]
        for (name, trigger) in timeChanges {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh(trigger) }
            })
        }
    }

    /// 日期可能改變時呼叫：依 StatsRefresh 的規則決定要不要重算
    func refresh(_ trigger: StatsRefresh.Trigger, now: Date = AppClock.now) {
        guard context != nil,
              StatsRefresh.needsRecompute(trigger, computedAt: computedAt, validUntil: snapshot.recoveryBoundary,
                                          now: now, calendar: calendar) else { return }
        recompute(now: now)
    }

    func scheduleRecompute() {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            recompute()
        }
    }

    func recompute(now: Date = AppClock.now) {
        guard let context else { return }
        let sessions = (try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? []
        let exercises = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        computedAt = now
        snapshot = StatsSnapshot.make(history: PlanHistory(sessions: sessions),
                                      exercises: exercises.map { PlanExercise($0) },
                                      now: now, calendar: calendar,
                                      cardioOnlyCounts: UserDefaults.standard.bool(forKey: WeeklyGoal.cardioOnlyCountsKey))
        scheduleBoundary(now: now)
    }

    /// 下一個滿 48 小時的時間到了就重算（App 在背景時睡著，回到前景時 refresh 也會檢查）
    private func scheduleBoundary(now: Date) {
        boundary?.cancel()
        guard let date = snapshot.recoveryBoundary else { return }
        let delay = date.timeIntervalSince(now)
        boundary = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.recompute()
        }
    }
}
