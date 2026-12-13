import Foundation
import Testing
@testable import LiftLog

/// CHANGE_21 §3、§6：「上次」「上一次」的寫法（全 App 只有 LastTime）
struct LastTimeTests {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Taipei")!
        return c
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 9) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    @Test func dayIsTodayYesterdayOrADate() {
        let now = date(2026, 12, 13, 8)
        #expect(LastTime.day(date(2026, 12, 13, 7), now: now, calendar: calendar) == "今天")
        // 昨天晚上：以日曆日計算
        #expect(LastTime.day(date(2026, 12, 12, 23), now: now, calendar: calendar) == "昨天")
        #expect(LastTime.day(date(2026, 11, 30), now: now, calendar: calendar) == "11/30")
        #expect(LastTime.day(date(2026, 1, 2), now: now, calendar: calendar) == "1/2")
        #expect(LastTime.day(date(2025, 11, 30), now: now, calendar: calendar) == "2025/11/30")
        // 跨年的昨天還是「昨天」
        #expect(LastTime.day(date(2025, 12, 31, 22), now: date(2026, 1, 1, 7), calendar: calendar) == "昨天")
    }

    @Test func columnUnderThePreviousLabel() {
        let now = date(2026, 12, 13)
        let text = { (v: SetValues, type: LogType) in
            LastTime.text(v, date: self.date(2026, 11, 30), logType: type, unit: .kg, place: .column, now: now, calendar: self.calendar)
        }
        #expect(text(SetValues(weightKg: 42.6, reps: 3), .weight) == "42.6 × 3・11/30")
        #expect(text(SetValues(weightKg: 0, reps: 8), .weight) == "8 下・11/30")
        #expect(text(SetValues(reps: 8), .weight) == "8 下・11/30")
        #expect(text(SetValues(weightKg: -20, reps: 5), .weight) == "-20 × 5・11/30")
        #expect(text(SetValues(weightKg: 19, reps: 5), .assisted) == "輔助 19 × 5・11/30")
        #expect(text(SetValues(reps: 12), .bodyweight) == "12 下・11/30")
        #expect(text(SetValues(weightKg: 10, reps: 12), .bodyweight) == "+10 × 12・11/30")
        #expect(text(SetValues(seconds: 45), .timed) == "45 秒・11/30")
        #expect(text(SetValues(incline: 8, speed: 6, minutes: 30), .cardio) == "30 分鐘・11/30")
        #expect(text(SetValues(), .weight) == nil)
        // 沒有日期時只有值
        #expect(LastTime.text(SetValues(weightKg: 60, reps: 5), date: nil, logType: .weight, unit: .kg, place: .column) == "60 × 5")
    }

    @Test func lineWithLastPrefix() {
        let now = date(2026, 12, 13)
        let line = { (v: SetValues, type: LogType) in
            LastTime.text(v, date: now, logType: type, unit: .kg, place: .line, now: now, calendar: self.calendar)
        }
        // 有重量：只有空間放重量
        #expect(line(SetValues(weightKg: 25, reps: 8), .weight) == "上次 25 kg・今天")
        // 重量是 0 或沒有重量：只寫次數（CHANGE_21 以前是「上次 0 kg」）
        #expect(line(SetValues(weightKg: 0, reps: 8), .weight) == "上次 8 下・今天")
        #expect(line(SetValues(reps: 8), .weight) == "上次 8 下・今天")
        // 計時、跑步機
        #expect(line(SetValues(seconds: 45), .timed) == "上次 45 秒・今天")
        #expect(line(SetValues(incline: 8, speed: 6, minutes: 30), .cardio) == "上次 30 分鐘・今天")
        // 負重量、輔助型：照原本的寫法帶次數
        #expect(line(SetValues(weightKg: -20, reps: 5), .weight) == "上次 -20 kg × 5・今天")
        #expect(line(SetValues(weightKg: 19, reps: 5), .assisted) == "上次 輔助 19 kg × 5・今天")
        // lbs
        #expect(LastTime.text(SetValues(weightKg: 60, reps: 5), date: nil, logType: .weight, unit: .lbs, place: .line) == "上次 132.5 lbs")
    }

    @Test func representativeSet() {
        let sets = [SetValues(kind: .warmup, weightKg: 100, reps: 1), SetValues(weightKg: 60, reps: 5), SetValues(weightKg: 65, reps: 3),
                    SetValues(weightKg: 65, reps: 4)]
        // 最重的一組（一樣重時次數多的），熱身組不算
        #expect(LastTime.representative(sets, logType: .weight) == SetValues(weightKg: 65, reps: 4))
        // 重量都是 0 或沒有：次數最多的一組
        let noWeight = [SetValues(weightKg: 0, reps: 8), SetValues(reps: 10)]
        #expect(LastTime.representative(noWeight, logType: .weight)?.reps == 10)
        // 負重量：輔助最少的一組（最重）
        #expect(LastTime.representative([SetValues(weightKg: -20, reps: 5), SetValues(weightKg: -10, reps: 3)], logType: .weight)?.weightKg == -10)
        #expect(LastTime.representative([SetValues(seconds: 30), SetValues(seconds: 45)], logType: .timed)?.seconds == 45)
        #expect(LastTime.representative([SetValues(minutes: 20), SetValues(minutes: 10)], logType: .cardio)?.minutes == 10)
        #expect(LastTime.representative([], logType: .weight) == nil)
    }

    /// SlotAdvice（接下來、縮起來的動作、處方說明、建立菜單、「下一次」卡）用同一個寫法
    @Test func slotAdviceUsesTheSameFormat() {
        let now = date(2026, 12, 13)
        let rdl = PlanExercise(id: UUID(), name: "單腳 RDL", category: .hipDominant, tags: [], isArchived: false, lastDate: nil,
                               meRotation: nil, deRotation: nil, logType: .weight, equipment: .dumbbell)
        let log = ExerciseLog(date: date(2026, 12, 12), role: .lowerAssist,
                              sets: [SetValues(weightKg: 0, reps: 8, isCompleted: true), SetValues(weightKg: 0, reps: 10, isCompleted: true)])
        let advice = SlotAdvice.make(role: .lowerAssist, exercise: rdl, logs: [log], unit: .kg, step: 1, now: now)
        #expect(advice.weightText?.hasPrefix("上次 10 下・") == true, "\(advice.weightText ?? "nil")")
    }
}
