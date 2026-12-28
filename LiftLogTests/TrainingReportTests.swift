import Foundation
import SwiftData
import Testing
@testable import LiftLog

/// CHANGE_25：訓練報告。區間、卡片和 Markdown 用的值、五種組的寫法、組完成間隔、整份 Markdown
@MainActor
struct TrainingReportTests {
    private typealias Source = TrainingReport.Source

    private let calendar: Calendar = {
        var base = Calendar(identifier: .gregorian)
        base.timeZone = TimeZone(identifier: "Asia/Taipei")!
        return ReportDate.calendar(base)
    }()

    private func date(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second))!
    }

    // MARK: 測試資料

    private let squat = PlanExercise(id: UUID(), name: "深蹲", category: .kneeDominant, tags: [.main], meRotation: 1, deRotation: 1,
                                     equipment: .barbell)
    private let deadlift = PlanExercise(id: UUID(), name: "六角槓硬舉", category: .hipDominant, tags: [.main], meRotation: 2,
                                        equipment: .barbell)
    private let bench = PlanExercise(id: UUID(), name: "臥推", category: .horizontalPush, tags: [.main], meRotation: 1, deRotation: 1,
                                     equipment: .barbell)
    private let splitSquat = PlanExercise(id: UUID(), name: "後腳抬高蹲", category: .kneeDominant, tags: [.unilateral], equipment: .dumbbell)
    private let pullUp = PlanExercise(id: UUID(), name: "輔助引體向上", category: .verticalPull, tags: [], logType: .assisted,
                                      equipment: .machine)
    private let treadmill = PlanExercise(id: UUID(), name: "跑步機", category: .cardio, tags: [], logType: .cardio, equipment: .machine)

    private var exercises: [PlanExercise] { [squat, deadlift, bench, splitSquat, pullUp, treadmill] }

    private func set(_ kg: Double?, _ reps: Int?, _ kind: SetKind = .normal, at: Date? = nil) -> SetValues {
        SetValues(kind: kind, weightKg: kg, reps: reps, isCompleted: true, completedAt: at)
    }

    private func run(_ minutes: Double) -> SetValues {
        SetValues(incline: 12, speed: 4, minutes: minutes, isCompleted: true)
    }

    private func entry(_ exercise: PlanExercise, _ role: Role, _ sets: [SetValues], note: String = "") -> Source.Entry {
        Source.Entry(item: PlanHistory.Item(exerciseID: exercise.id, category: exercise.category, tags: exercise.tags,
                                            role: role, sets: sets), note: note)
    }

    private func session(_ start: Date, _ dayType: DayType? = nil, minutes: Double = 60, title: String = "", note: String = "",
                         hasTime: Bool = true, _ entries: [Source.Entry]) -> Source.Session {
        Source.Session(start: start, end: start.addingTimeInterval(minutes * 60), hasTime: hasTime, title: title, note: note,
                       dayType: dayType, entries: entries)
    }

    private var december: ReportPeriod { ReportPeriod(from: date(11, 30), through: date(12, 27), calendar: calendar) }

    private func report(_ sessions: [Source.Session], weights: [BodyWeightLog.Entry] = [], period: ReportPeriod? = nil,
                        unit: WeightUnit = .kg, goal: Int = 3, cardioOnlyCounts: Bool = false, now: Date? = nil) -> TrainingReport {
        TrainingReport.make(Source(sessions: sessions, exercises: exercises, bodyWeights: weights), period: period ?? december,
                            settings: .init(unit: unit, weeklyGoal: goal, cardioOnlyCounts: cardioOnlyCounts),
                            now: now ?? date(12, 27, 15, 51), calendar: calendar)
    }

    // MARK: 區間

    @Test func periodIncludesBothEndsInFull() {
        let squats = [entry(squat, .maxEffort, [set(100, 3)])]
        let first = date(11, 30), last = date(12, 27, 23, 59, 59)
        let result = report([session(date(11, 29, 23, 59, 59), .meLower, squats), session(first, .meLower, squats),
                             session(last, .meLower, squats), session(date(12, 28), .meLower, squats)])
        #expect(result.period.days == 28)
        #expect(result.sessions.map(\.date) == [first, last])
        #expect(result.current.trainingDays == 2 && result.current.sets == 2 && result.dayTypes == [.meLower: 2])
        // 前一天的在前一段，後一天的兩段都沒有
        #expect(result.previous.trainingDays == 1 && result.previous.sets == 1)
    }

    @Test func previousPeriodIsAdjacentAndEquallyLong() {
        for days in [1, 14, 28, 56, 731] {
            let start = calendar.date(byAdding: .day, value: 1 - days, to: date(12, 27))!
            let period = ReportPeriod(from: start, through: date(12, 27), calendar: calendar)
            let previous = period.previous(calendar: calendar)
            #expect(period.days == days && previous.days == days)
            #expect(previous.end == period.start && !previous.range.overlaps(period.range))
        }
    }

    @Test func rangesEndToday() {
        let now = date(12, 27, 15, 51)
        for (range, days, first) in [(ReportRange.twoWeeks, 14, date(12, 14)), (.fourWeeks, 28, date(11, 30)), (.eightWeeks, 56, date(11, 2))] {
            let period = range.period(custom: "2026-01-01,2026-01-02", now: now, calendar: calendar)
            #expect(period.days == days && period.start == first && period.lastDay == date(12, 27))
        }
    }

    @Test func customRangeStaysInOrderAndNotInTheFuture() {
        let now = date(12, 27, 15, 51)
        func custom(_ text: String) -> ReportPeriod { ReportRange.custom.period(custom: text, now: now, calendar: calendar) }
        #expect(custom("2026-11-05,2026-11-20") == ReportPeriod(from: date(11, 5), through: date(11, 20), calendar: calendar))
        // 結束日晚於今天：到今天為止；開始日晚於結束日：同一天
        #expect(custom("2026-12-01,2027-01-05").lastDay == date(12, 27))
        let reversed = custom("2026-12-20,2026-12-10")
        #expect(reversed.start == date(12, 10) && reversed.days == 1)
        // 沒記過、讀不懂：最近 4 週
        #expect(custom("").days == 28 && custom("2026-12").days == 28)
    }

    @Test func datesAreGregorianWhateverTheDeviceCalendar() {
        var taiwan = Calendar(identifier: .republicOfChina)
        taiwan.timeZone = calendar.timeZone
        #expect(ReportDate.iso(date(12, 27), calendar: ReportDate.calendar(taiwan)) == "2026-12-27")
    }

    // MARK: 摘要

    /// 同一段時間：天數、組數、有氧分鐘和「訓練狀態」一樣（同一天兩次、只有有氧、只有熱身都有）
    @Test(arguments: [false, true]) func volumeMatchesTrainingStatus(cardioOnlyCounts: Bool) {
        let now = date(12, 27, 15, 51)      // 週日：本週是 12/21～12/27
        let sessions = [
            session(date(12, 21, 7), .meUpper, [entry(bench, .maxEffort, [set(40, 5, .warmup), set(80, 3), set(85, 2, .max)])]),
            session(date(12, 21, 19), .deLower, [entry(squat, .dynamicEffort, [set(60, 2), set(60, 2)])]),
            session(date(12, 23, 19), nil, [entry(treadmill, .cardio, [run(30)])]),
            session(date(12, 27, 9), .meLower, [entry(squat, .maxEffort, [set(100, 3)]), entry(treadmill, .cardio, [run(12.5)])]),
            session(date(12, 20, 9), .deUpper, [entry(bench, .dynamicEffort, [set(50, 3)])]),
        ]
        let history = Source(sessions: sessions, exercises: exercises).history
        let days = TrainingCount.days(history.sessions, cardioOnlyCounts: cardioOnlyCounts, calendar: calendar)
        let week = TrainingStatus.make(history: history, exercises: exercises, countedDays: days, nextDayType: .meLower,
                                       now: now, calendar: calendar).thisWeek
        let period = ReportPeriod(from: date(12, 21), through: now, calendar: calendar)
        let result = report(sessions, period: period, cardioOnlyCounts: cardioOnlyCounts)
        #expect(result.current.trainingDays == week.days && week.days == (cardioOnlyCounts ? 3 : 2))
        #expect(result.current.sets == week.sets && week.sets == 5)
        #expect(result.current.cardioMinutes == week.cardioMinutes && week.cardioMinutes == 42.5)
        #expect(result.dayTypes == [.meUpper: 1, .deLower: 1, .meLower: 1] && result.otherSessions == 1)
    }

    @Test func targetDaysRound() {
        func target(_ days: Int, goal: Int) -> Int {
            let first = calendar.date(byAdding: .day, value: 1 - days, to: date(12, 27))!
            return report([], period: ReportPeriod(from: first, through: date(12, 27), calendar: calendar), goal: goal).targetDays
        }
        #expect(target(28, goal: 3) == 12 && target(14, goal: 4) == 8)
        #expect(target(10, goal: 3) == 4)    // 4.29
        #expect(target(4, goal: 3) == 2)     // 1.71
    }

    @Test func bodyWeightIsLastMinusFirstInsideThePeriod() throws {
        func weigh(_ day: Date, _ kg: Double) -> BodyWeightLog.Entry { .init(date: day, kg: kg) }
        let outside = [weigh(date(11, 29, 7), 75), weigh(date(12, 28, 7), 60)]
        #expect(report([], weights: outside).bodyWeight == nil)
        // 只有一筆：卡片不顯示變化
        let one = report([], weights: outside + [weigh(date(12, 26, 7), 72)])
        #expect(one.bodyWeight?.count == 1 && one.bodyWeightDelta == nil)
        #expect(one.markdown().text().contains("\n- 體重：72（12/26，共 1 筆）\n"))
        // 同一天兩筆只算最晚的一筆
        let several = [weigh(date(12, 1, 7), 73), weigh(date(12, 1, 21), 72.4), weigh(date(12, 10, 7), 74), weigh(date(12, 26, 7), 72)]
        let many = report([], weights: outside + several)
        #expect(many.bodyWeight?.count == 3 && many.bodyWeightDelta == "−0.4")
        #expect(many.markdown().text().contains("\n- 體重：72.4 → 72（12/1 → 12/26，共 3 筆）\n"))
        // 變化是畫面上兩個數字的差：72.46 顯示 72.5，72.04 顯示 72
        #expect(report([], weights: [weigh(date(12, 1), 72.46), weigh(date(12, 2), 72.04)]).bodyWeightDelta == "−0.5")
        #expect(report([], weights: [weigh(date(12, 1), 72), weigh(date(12, 2), 72.5)]).bodyWeightDelta == "+0.5")
        #expect(report([], weights: [weigh(date(12, 1), 72), weigh(date(12, 2), 72.04)]).bodyWeightDelta == "0")
        // 磅：到 0.5
        let pounds = report([], weights: [weigh(date(12, 1), Units.lbsToKg(160)), weigh(date(12, 2), Units.lbsToKg(158.5))], unit: .lbs)
        #expect(pounds.bodyWeightDelta == "−1.5")
    }

    // MARK: 主項

    @Test func mainLifts() throws {
        let sessions = [
            // 區間前：深蹲 90 天內最好的是 100×3（110）；更早有更高的，不取
            session(date(6, 1, 9), .meLower, [entry(squat, .maxEffort, [set(120, 3)])]),
            session(date(11, 20, 9), .meLower, [entry(squat, .maxEffort, [set(100, 3)])]),
            // 臥推 90 天內沒有：取全期
            session(date(5, 18, 9), .meUpper, [entry(bench, .maxEffort, [set(70, 3)])]),
            // 區間內：深蹲兩次 ME、一次 DE；熱身和超過 10 下的不算；臥推只做過 DE；六角槓硬舉以前沒有紀錄
            session(date(12, 1, 9), .meLower, [entry(squat, .maxEffort, [set(130, 2, .warmup), set(100, 5), set(90, 12)])]),
            session(date(12, 8, 9), .deLower, [entry(squat, .dynamicEffort, [set(60, 2)])]),
            session(date(12, 10, 9), .deUpper, [entry(bench, .dynamicEffort, [set(45, 3)])]),
            session(date(12, 15, 9), .deUpper, [entry(bench, .dynamicEffort, [set(45, 3)]), entry(bench, .push, [set(60, 8)])]),
            session(date(12, 18, 9), .meLower, [entry(deadlift, .maxEffort, [set(140, 1, .max)])]),
            session(date(12, 22, 9), .meLower, [entry(squat, .maxEffort, [set(105, 3)])]),
            // 只當輔助做過的不列
            session(date(12, 23, 9), .meUpper, [entry(splitSquat, .lowerAssist, [set(16, 10)])]),
        ]
        let result = report(sessions)
        #expect(result.mainLifts.map(\.name) == ["深蹲", "六角槓硬舉", "臥推"])
        let squatLift = result.mainLifts[0], deadliftLift = result.mainLifts[1], benchLift = result.mainLifts[2]
        #expect(result.weight(try #require(squatLift.before).kg) == "110" && squatLift.before?.date == date(11, 20, 9))
        #expect(result.weight(try #require(squatLift.within).kg) == "116.7" && squatLift.within?.date == date(12, 1, 9))
        #expect(squatLift.maxEffort == 2 && squatLift.dynamicEffort == 1)
        #expect(deadliftLift.before == nil && deadliftLift.within?.date == date(12, 18, 9))
        #expect(benchLift.isDynamicOnly && benchLift.within == nil && benchLift.dynamicEffort == 2)
        #expect(benchLift.before?.date == date(5, 18, 9))
        // 卡片只列 ME 做過的
        #expect(result.maxEffortLifts.map(\.name) == ["深蹲", "六角槓硬舉"])
        // 和現有的規則同一個值
        let logs = Source(sessions: sessions, exercises: exercises).history.logs(for: squat.id)
        let before = logs.filter { $0.date < date(11, 30) }.map { SessionSets(sessionID: UUID(), date: $0.date, sets: $0.sets) }
        let expected = PersonalRecords.estimated1RM(before, now: date(11, 30), calendar: calendar)
        #expect(squatLift.before?.kg == expected?.record.value)

        let text = result.markdown().text()
        #expect(text.contains("\n| 深蹲 | 110（11/20） | 116.7（12/1） | 2 | 1 |\n"))
        #expect(text.contains("\n| 六角槓硬舉 | — | 144.7（12/18） | 1 | 0 |\n"))
        #expect(text.contains("\n| 臥推 | 77（5/18） | 只做過 DE | 0 | 2 |\n"))
    }

    /// 區間前的「近 90 天」從區間開始的那一刻往前算；區間內不管多長都取整段最好的
    @Test func estimateWindows() {
        let sessions = [
            // 11/30 往前 81 天（12/27 往前 108 天）：算在區間前的 90 天裡
            session(date(9, 10, 9), .meLower, [entry(squat, .maxEffort, [set(105, 3)])]),
            session(date(11, 20, 9), .meLower, [entry(squat, .maxEffort, [set(100, 3)])]),
            session(date(12, 22, 9), .meLower, [entry(squat, .maxEffort, [set(95, 3)])]),
        ]
        let four = report(sessions).mainLifts.first
        #expect(four?.before?.date == date(9, 10, 9) && four?.within?.date == date(12, 22, 9))
        let year = ReportPeriod(from: date(1, 1), through: date(12, 27), calendar: calendar)
        let long = report(sessions, period: year).mainLifts.first
        #expect(long?.before == nil && long?.within?.date == date(9, 10, 9))
    }

    // MARK: 一組的寫法

    private func listed(_ values: SetValues, _ logType: LogType, _ equipment: Equipment = .barbell, unit: WeightUnit = .kg) -> String {
        SetFormat.listed(values, logType: logType, equipment: equipment, unit: unit)
    }

    @Test func fiveKindsOfSets() {
        #expect(listed(set(60, 5), .weight) == "60×5")
        #expect(listed(set(42.5, 5), .weight) == "42.5×5")
        #expect(listed(set(20, 5), .assisted, .machine) == "輔助 20×5")
        #expect(listed(set(0, 5), .assisted, .machine) == "自重×5")
        #expect(listed(set(nil, 12), .bodyweight, .bodyweight) == "12 下")
        #expect(listed(set(10, 12), .bodyweight, .bodyweight) == "+10×12")
        #expect(listed(SetValues(seconds: 45), .timed, .bodyweight) == "45 秒")
        #expect(listed(SetValues(weightKg: 24, seconds: 60), .timed, .kettlebell) == "+24×60 秒")
        #expect(listed(run(30), .cardio, .machine) == "坡度 12、速度 4、30 分鐘")
    }

    /// 自重器材的重量型：負重量是輔助（輔助 20 kg 記 −20 kg）
    @Test func negativeLoadReadsAsAssistance() {
        #expect(listed(set(-20, 5), .weight, .bodyweight) == "輔助 20×5")
        #expect(listed(set(5, 5), .weight, .bodyweight) == "+5×5")
        #expect(listed(set(0, 8), .weight, .bodyweight) == "8 下" && listed(set(nil, 8), .weight, .bodyweight) == "8 下")
    }

    @Test func poundsUseTheSameRoundingAsTheApp() {
        #expect(listed(set(60, 5), .weight, unit: .lbs) == "132.5×5")
        #expect(listed(set(-20, 5), .weight, .bodyweight, unit: .lbs) == "輔助 44×5")
        #expect(listed(set(10, 12), .bodyweight, .bodyweight, unit: .lbs) == "+22×12")
        #expect(listed(run(30), .cardio, .machine, unit: .lbs) == "坡度 12、速度 4、30 分鐘")
    }

    @Test func missingValuesShowAQuestionMark() {
        #expect(listed(set(55, nil), .weight) == "55×？")
        #expect(listed(set(nil, 5), .weight) == "？×5" && listed(set(nil, nil), .weight) == "？×？")
        #expect(listed(set(20, nil), .assisted, .machine) == "輔助 20×？" && listed(set(nil, 5), .assisted, .machine) == "輔助 ？×5")
        #expect(listed(set(nil, nil), .bodyweight, .bodyweight) == "？ 下")
        #expect(listed(SetValues(), .timed, .bodyweight) == "？ 秒" && listed(SetValues(seconds: 60), .timed, .dumbbell) == "？×60 秒")
        #expect(listed(SetValues(incline: 12), .cardio, .machine) == "坡度 12、？ 分鐘")
    }

    @Test func headerNamesTheUnit() {
        let sessions = [session(date(12, 1, 9), .meLower, [entry(squat, .maxEffort, [set(60, 5)])])]
        let kg = report(sessions).markdown().text(), lbs = report(sessions, unit: .lbs).markdown().text()
        #expect(kg.contains("\n單位：kg\n") && kg.contains("  - 正式 60×5"))
        #expect(lbs.contains("\n單位：lbs\n") && lbs.contains("  - 正式 132.5×5"))
    }

    // MARK: 組完成間隔

    @Test func intervals() {
        let start = date(12, 1, 19), end = date(12, 1, 20)
        func done(_ seconds: [Double]) -> [SetValues] { seconds.map { set(60, 5, at: start.addingTimeInterval($0)) } }
        #expect(TrainingReport.intervals(done([60, 250, 470]), end: end, hasTime: true) == [190, 220])
        // 補登：完成時間都是訓練的結束時間
        #expect(TrainingReport.intervals(done([3600, 3600, 3600]), end: end, hasTime: true).isEmpty)
        // 沒有時間資料的舊紀錄
        #expect(TrainingReport.intervals(done([60, 250, 470]), end: end, hasTime: false).isEmpty)
        // 事後補打勾的一組記在結束時間，不是真的間隔
        #expect(TrainingReport.intervals(done([60, 250, 3600]), end: end, hasTime: true).isEmpty)
        // 任何一個差值小於等於 0、缺完成時間、只有一組
        #expect(TrainingReport.intervals(done([60, 60, 470]), end: end, hasTime: true).isEmpty)
        #expect(TrainingReport.intervals(done([60, 250, 200]), end: end, hasTime: true).isEmpty)
        #expect(TrainingReport.intervals(done([60]) + [set(60, 5)], end: end, hasTime: true).isEmpty)
        #expect(TrainingReport.intervals(done([60]), end: end, hasTime: true).isEmpty)
    }

    @Test func intervalLineOnlyWhenKnown() {
        let start = date(12, 1, 19)
        let sets = [60.0, 250, 470].map { set(60, 5, at: start.addingTimeInterval($0)) }
        func text(hasTime: Bool) -> String {
            report([session(start, .meLower, hasTime: hasTime, [entry(squat, .maxEffort, sets)])]).markdown().text()
        }
        #expect(text(hasTime: true).contains("### 2026-12-01（二）ME 下肢・60 分鐘\n") && text(hasTime: true).contains("\n  - 組完成間隔：3:10, 3:40\n"))
        // 沒有時間資料：時長也不寫
        #expect(text(hasTime: false).contains("### 2026-12-01（二）ME 下肢\n") && !text(hasTime: false).contains("- 組完成間隔"))
    }

    // MARK: 段落

    @Test func emptySectionsAreLeftOut() {
        let plain = report([session(date(12, 1, 9), title: "上肢訓練", [entry(splitSquat, .lowerAssist, [set(16, 10)])])])
        let text = plain.markdown().text()
        for missing in ["## 想說的", "體重", "## 主項估算 1RM", "- 有氧：", "備註"] { #expect(!text.contains(missing), "不該有「\(missing)」") }
        #expect(text.contains("、其他 1\n") && text.contains("（二）上肢訓練・60 分鐘"))
        // 只有空白也算沒填
        #expect(plain.markdown().text(message: " \n ") == text)
        // 只有有氧：沒有分類的組數
        #expect(!report([session(date(12, 1, 9), nil, [entry(treadmill, .cardio, [run(30)])])]).markdown().text().contains("## 各分類組數"))
    }

    @Test func emptyPeriod() {
        let result = report([session(date(10, 1, 9), .meLower, [entry(squat, .maxEffort, [set(100, 3)])]),
                             // 沒有任何完成組的訓練不算
                             session(date(12, 1, 9), .meLower, [entry(squat, .maxEffort, [])])])
        #expect(result.isEmpty && result.current.trainingDays == 0 && result.dayTypes.isEmpty)
        #expect(!result.markdown().text().contains("## 訓練紀錄"))
    }

    @Test func userTextIsKeptAsIs() {
        let message = "左肩 *有點緊*\n\n- 想問：要不要換 | 動作？"
        let result = report([session(date(12, 1, 9), .meLower, note: "睡不好\n早餐沒吃", [
            entry(squat, .maxEffort, [set(100, 3)], note: "腰有點鬆\n下次綁腰帶"),
        ])])
        let text = result.markdown().text(message: message)
        #expect(text.contains("\n\n## 想說的\n\(message)\n\n## 摘要\n"))
        #expect(text.contains("\n備註：睡不好\n早餐沒吃\n"))
        // 換行後的字留在同一個項目裡
        #expect(text.contains("\n  - 備註：腰有點鬆\n    下次綁腰帶\n"))
    }

    @Test func otherYearsShowTheYear() {
        let period = ReportPeriod(from: date(12, 20), through: date(1, 10, year: 2027), calendar: calendar)
        let result = report([], period: period)
        #expect(result.shortDate(date(1, 5, year: 2027)) == "1/5" && result.shortDate(date(12, 22)) == "2026/12/22")
    }

    /// 整份 Markdown 和固定的範例文字完全相同
    @Test func wholeMarkdown() {
        let start = date(12, 22, 19)
        func timed(_ kg: Double, _ reps: Int, _ kind: SetKind, _ seconds: Double) -> SetValues {
            set(kg, reps, kind, at: start.addingTimeInterval(seconds))
        }
        let sessions = [
            session(date(11, 18, 19), .meUpper, [entry(bench, .maxEffort, [set(70, 1)])]),
            session(date(11, 20, 19), .meLower, [entry(squat, .maxEffort, [set(90, 3), set(90, 3)])]),
            session(date(12, 5, 19), title: "引體測試", hasTime: false, [entry(pullUp, .pull, [set(20, 5), set(0, nil, .max)])]),
            session(date(12, 15, 19), .deUpper, minutes: 45, [entry(bench, .dynamicEffort, [set(42.5, 3), set(42.5, 3)])]),
            session(start, .meLower, minutes: 62, note: "睡不好", [
                entry(squat, .maxEffort, [timed(60, 5, .warmup, 60), timed(80, 3, .warmup, 250), timed(90, 3, .normal, 470),
                                           timed(95, 3, .normal, 715)],
                      note: "最後一組腰有點鬆"),
                entry(splitSquat, .lowerAssist, [set(16, 10), set(16, 10), set(16, 8)]),
                entry(treadmill, .cardio, [run(30)]),
            ]),
        ]
        let weights = [BodyWeightLog.Entry(date: date(12, 1, 7), kg: 72.4), BodyWeightLog.Entry(date: date(12, 26, 7), kg: 72)]
        let markdown = report(sessions, weights: weights, now: date(12, 28, 15, 51)).markdown()
        #expect(markdown.fileName == "LiftLog_2026-11-30_2026-12-27.md")
        #expect(markdown.text(message: "左肩推的時候有點緊，想知道 DE 日要不要調整。") == """
        # LiftLog 訓練報告
        區間：2026-11-30～2026-12-27（28 天）
        匯出：2026-12-28 15:51
        單位：kg
        寫法：啞鈴和壺鈴是單顆的重量，單邊動作的次數是單邊；「輔助 20×5」是輔助 20 做 5 下，「+10×12」是自重再加 10；「？」是沒有記錄；「組完成間隔」是前後兩組打勾的時間差，包含做組的時間
        格式版本：1

        ## 想說的
        左肩推的時候有點緊，想知道 DE 日要不要調整。

        ## 摘要
        - 訓練天數：3（目標 12，每週 3 天）；前一段 28 天：2
        - 完成組數：9（不含熱身和有氧）；前一段：3
        - 有氧：30 分鐘；前一段：0 分鐘
        - 日型次數：ME 下肢 1、ME 上肢 0、DE 下肢 0、DE 上肢 1、其他 1
        - 體重：72.4 → 72（12/1 → 12/26，共 2 筆）

        ## 主項估算 1RM
        | 動作 | 區間前（日期） | 區間內（日期） | ME 次數 | DE 次數 |
        |---|---|---|---|---|
        | 深蹲 | 99（11/20） | 104.5（12/22） | 1 | 0 |
        | 臥推 | 72.3（11/18） | 只做過 DE | 0 | 1 |

        ## 各分類組數
        | 分類 | 區間 | 前一段 |
        |---|---|---|
        | 下肢推 | 5 | 2 |
        | 下肢拉 | 0 | 0 |
        | 上肢水平推 | 2 | 1 |
        | 上肢水平拉 | 0 | 0 |
        | 上肢垂直推 | 0 | 0 |
        | 上肢垂直拉 | 2 | 0 |
        | 核心 | 0 | 0 |
        | 補強 | 0 | 0 |

        ## 訓練紀錄
        ### 2026-12-05（六）引體測試
        - 輔助引體向上｜拉
          - 正式 輔助 20×5；MAX 自重×？

        ### 2026-12-15（二）DE 上肢・45 分鐘
        - 臥推｜DE 主項
          - 正式 42.5×3, 42.5×3

        ### 2026-12-22（二）ME 下肢・62 分鐘
        備註：睡不好
        - 深蹲｜ME 主項
          - 熱身 60×5, 80×3；正式 90×3, 95×3
          - 組完成間隔：3:10, 3:40, 4:05
          - 備註：最後一組腰有點鬆
        - 後腳抬高蹲｜下肢輔助
          - 正式 16×10, 16×10, 16×8
        - 跑步機｜有氧
          - 坡度 12、速度 4、30 分鐘

        ## 系統設定
        - 主項輪替
          - ME 下肢：深蹲 → 六角槓硬舉
          - ME 上肢：臥推
          - DE 下肢：深蹲
          - DE 上肢：臥推
        - 每週目標：3 天；只有有氧的訓練也算：否
        - 最後一次各日型：ME 下肢 12/22、ME 上肢 11/18、DE 下肢 沒有紀錄、DE 上肢 12/15

        """)
    }

    // MARK: 讀取和檔案

    /// 從資料庫讀：進行中的訓練不算、沒打勾的組不算，備註、日型、時間照原樣；封存的主項不在輪替表
    @Test func loadsEndedSessionsAndCompletedSets() async throws {
        let container = try ModelContainer(for: LiftLogStore.schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        let press = Exercise(name: "臥推", category: .horizontalPush, tags: [.main], equipment: .barbell, meRotation: 1)
        let floorPress = Exercise(name: "地板臥推", category: .horizontalPush, tags: [.main], equipment: .barbell, isArchived: true, meRotation: 2)
        [press, floorPress].forEach(context.insert)
        func add(_ start: Date, ended: Bool, hasTime: Bool = true) {
            let session = WorkoutSession(startedAt: start, endedAt: ended ? start.addingTimeInterval(3000) : nil, note: "不錯",
                                         hasTime: hasTime, dayType: .meUpper)
            context.insert(session)
            let item = SessionExercise(session: session, exercise: press, order: 0, note: "停一下", role: .maxEffort)
            context.insert(item)
            context.insert(SetRecord(sessionExercise: item, order: 1, weightKg: 85, reps: 2, isCompleted: true, completedAt: start.addingTimeInterval(400)))
            context.insert(SetRecord(sessionExercise: item, order: 0, weightKg: 80, reps: 3, isCompleted: true, completedAt: start.addingTimeInterval(200)))
            context.insert(SetRecord(sessionExercise: item, order: 2, weightKg: 90, reps: 1))
        }
        add(date(12, 10, 19), ended: true)
        add(date(12, 27, 14), ended: false)
        context.insert(BodyWeight(date: date(12, 11, 7), kg: 70))
        try context.save()

        let source = try await TrainingReport.Source.load(from: container)
        let (result, markdown) = await TrainingReport.prepare(source, period: december, settings: .init(unit: .kg, weeklyGoal: 3, cardioOnlyCounts: false),
                                                              now: date(12, 27, 15), calendar: calendar)
        #expect(result.sessions.count == 1 && result.bodyWeight?.count == 1)
        #expect(markdown.text().contains("""
        ### 2026-12-10（四）ME 上肢・50 分鐘
        備註：不錯
        - 臥推｜ME 主項
          - 正式 80×3, 85×2
          - 組完成間隔：3:20
          - 備註：停一下
        """))
        #expect(result.rotations == [.meUpper: ["臥推"]])
        #expect(result == TrainingReport.make(source, period: december, settings: result.settings, now: date(12, 27, 15), calendar: calendar))
    }

    @Test func fileHoldsTheSameTextAsCopy() async throws {
        let markdown = report([session(date(12, 1, 9), .meLower, [entry(squat, .maxEffort, [set(100, 3)])])]).markdown()
        let file = TrainingReportFile()
        let first = try await file.write(markdown, message: "第一次")
        #expect(first.lastPathComponent == markdown.fileName && first.pathExtension == "md")
        // 改了輸入再寫一次：同一個檔案、最新的內容，UTF-8
        let second = try await file.write(markdown, message: "第二次")
        #expect(second == first)
        #expect(try String(contentsOf: second, encoding: .utf8) == markdown.text(message: "第二次"))
        await file.removeAll()
        #expect(!FileManager.default.fileExists(atPath: second.path()))
    }
}
