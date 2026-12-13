import Foundation
import SwiftData
import Testing
@testable import LiftLog

/// CHANGE_19 §3：訓練畫面「目前這組」的重量轉盤。每一格是設定頁的進位（槓鈴 2.5 kg），往左拖加重、不小於 0；
/// 用轉盤和次數改值再按「完成第 N 組」，結果和在表格輸入再打勾一樣（同一個 WorkoutService.complete）
@MainActor
struct WeightDialTests {
    @Test func dragDistanceBecomesSteps() {
        // 往左拖（負的位移）是加重；過了半格才算一格
        #expect(WeightDial.steps(translation: -14) == 1)
        #expect(WeightDial.steps(translation: -7) == 1)
        #expect(WeightDial.steps(translation: -6) == 0)
        #expect(WeightDial.steps(translation: 30) == -2)
        #expect(WeightDial.steps(translation: 0) == 0)
    }

    @Test func valuesSnapToTheStepAndStayInRange() {
        let range = WeightDial.range(allowsNegative: false)
        #expect(WeightDial.value(start: 50, steps: 1, step: 2.5, range: range) == 52.5)
        #expect(WeightDial.value(start: 50, steps: -4, step: 2.5, range: range) == 40)
        // 不在格子上的值：走一格時先對齊
        #expect(WeightDial.value(start: 42.6, steps: 1, step: 2.5, range: range) == 45)
        // 沒有走：不改（不會因為碰到轉盤就把 42.6 改成 42.5）
        #expect(WeightDial.value(start: 42.6, steps: 0, step: 2.5, range: range) == 42.6)
        // 不在格子上：第一格走到那個方向最近的格子（CHANGE_21 §5-2）
        #expect(WeightDial.value(start: 42.6, steps: -1, step: 2.5, range: range) == 42.5)
        #expect(WeightDial.value(start: 31.8, steps: 2, step: 2.5, range: range) == 35)
        #expect(WeightDial.value(start: 31.8, steps: -2, step: 2.5, range: range) == 27.5)
        // 不小於 0
        #expect(WeightDial.value(start: 2.5, steps: -3, step: 2.5, range: range) == 0)
        // 可以記負數的動作（輔助引體向上）
        #expect(WeightDial.value(start: 0, steps: -2, step: 2.5, range: WeightDial.range(allowsNegative: true)) == -5)
        // 其他器材 1 kg 一格、lbs 5 lb 一格
        #expect(WeightDial.value(start: 16, steps: 1, step: 1, range: range) == 17)
        #expect(WeightDial.value(start: 220.5, steps: 1, step: 5, range: range) == 225)
    }

    @Test func ticksAroundTheValue() {
        let range = WeightDial.range(allowsNegative: false)
        let ticks = WeightDial.ticks(around: 50, step: 2.5, count: 4, range: range)
        #expect(ticks.map(\.value) == [40, 42.5, 45, 47.5, 50, 52.5, 55, 57.5, 60])
        #expect(ticks.filter(\.isMajor).map(\.value) == [40, 50, 60])
        #expect(ticks.first { $0.offset == 0 }?.value == 50)
        // 接近 0：不畫負的刻度
        #expect(WeightDial.ticks(around: 2.5, step: 2.5, count: 4, range: range).map(\.value).min() == 0)
        #expect(WeightDial.majorEvery(step: 2.5) == 10 && WeightDial.majorEvery(step: 1) == 5 && WeightDial.majorEvery(step: 5) == 20)
    }

    @Test func repsStayBetweenOneAndNinetyNine() {
        #expect(WeightDial.reps(nil, by: 1) == 1)
        #expect(WeightDial.reps(5, by: 1) == 6)
        #expect(WeightDial.reps(1, by: -1) == 1)
        #expect(WeightDial.reps(99, by: 1) == 99)
    }

    /// 轉盤和次數改的是那一組的值；「完成第 N 組」和表格的 ✓ 同一個函式，記下來的一樣
    @Test func completingFromThePanelRecordsTheSameSetAsTypingAndChecking() throws {
        func session() throws -> (ModelContext, WorkoutService, SetRecord) {
            let context = ModelContext(try ModelContainer(for: LiftLogStore.schema,
                                                          configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
            let bench = Exercise(name: "臥推", category: .horizontalPush, equipment: .barbell)
            context.insert(bench)
            let defaults = try #require(UserDefaults(suiteName: "WeightDialTests.\(UUID().uuidString)"))
            let service = WorkoutService(context: context, restTimer: RestTimer(defaults: defaults, notifications: SilentNotifications()),
                                         defaults: defaults)
            let workout = WorkoutActions.start(with: [bench], roles: [.dynamicEffort], in: context)
            return (context, service, try #require(workout.nextSet()?.set))
        }
        // 轉盤：從 50 kg 往左拖兩格，次數從 3 加到 5
        let (_, panelService, panelSet) = try session()
        let step = RoundingSteps.step(equipment: .barbell, unit: .kg, defaults: UserDefaults(suiteName: "WeightDialTests.steps")!)
        panelSet.weightKg = WeightDial.value(start: 50, steps: WeightDial.steps(translation: -28), step: step,
                                             range: WeightDial.range(allowsNegative: false))
        panelSet.reps = WeightDial.reps(WeightDial.reps(3, by: 1), by: 1)
        #expect(panelService.complete(panelSet))
        // 表格：輸入 55 和 5，打勾
        let (_, tableService, tableSet) = try session()
        tableSet.weightKg = 55
        tableSet.reps = 5
        #expect(tableService.complete(tableSet))

        var panel = panelSet.values, table = tableSet.values
        #expect(panel.weightKg == 55 && panel.reps == 5 && panel.isCompleted)
        (panel.completedAt, table.completedAt) = (nil, nil)
        #expect(panel == table)
    }
}

/// 測試用：不排本機通知
private final class SilentNotifications: RestNotifying {
    func schedule(at endDate: Date) {}
    func cancel() {}
}
