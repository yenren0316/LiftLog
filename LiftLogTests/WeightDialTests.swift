import Foundation
import SwiftData
import Testing
@testable import LiftLog

/// CHANGE_19 §3、CHANGE_21 §5-3：訓練畫面「目前這組」的重量尺。每一格是動作的每格重量（預設是設定頁的進位，槓鈴 2.5 kg），
/// 往左捲加重、不小於 0；用重量尺和次數改值再按「完成第 N 組」，結果和在表格輸入再打勾一樣（同一個 WorkoutService.complete）
@MainActor
struct WeightDialTests {
    /// CHANGE_21 §5-3：捲動的位置換成中間那一格（第 k 格是 k × 一格）
    @Test func scrollOffsetBecomesTheCenteredTick() {
        let indices = WeightDial.indices(step: 2.5, range: WeightDial.range(allowsNegative: false))
        #expect(indices == 0...399)
        // 第一格在中間時位移是 −留白；往左捲（位移變大）是加重，過了半格才算下一格
        #expect(WeightDial.index(offset: -100, leadingInset: 100, first: 0) == 0)
        #expect(WeightDial.index(offset: -100 + 14, leadingInset: 100, first: 0) == 1)
        #expect(WeightDial.index(offset: -100 + 6, leadingInset: 100, first: 0) == 0)
        #expect(WeightDial.index(offset: -100 + 14 * 22, leadingInset: 100, first: 0) == 22)
        #expect(WeightDial.value(index: 22, step: 2.5) == 55)
        // 可以記負數：−200 起
        let negative = WeightDial.indices(step: 2.5, range: WeightDial.range(allowsNegative: true))
        #expect(negative.lowerBound == -80 && WeightDial.value(index: negative.lowerBound, step: 2.5) == -200)
        #expect(WeightDial.index(offset: -100, leadingInset: 100, first: -80) == -80)
        // 0.1 這種格子沒有浮點誤差
        #expect(WeightDial.value(index: 65, step: 0.1) == 6.5)
        // 直接輸入的 31.8：尺停在最接近的格子（32.5），範圍外停在兩端
        #expect(WeightDial.index(nearest: 31.8, step: 2.5, in: indices) == 13)
        #expect(WeightDial.index(nearest: -5, step: 2.5, in: indices) == 0)
        // 每格 0.3：範圍的兩端不在格子上時取裡面的格子
        #expect(WeightDial.indices(step: 0.3, range: 0...1) == 0...3)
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

    @Test func majorTicks() {
        #expect((0...8).filter { WeightDial.isMajor(index: $0, step: 2.5, major: 10) } == [0, 4, 8])
        #expect(WeightDial.isMajor(index: -8, step: 2.5, major: 10))
        #expect(!WeightDial.isMajor(index: 3, step: 1.25, major: 6.25))
        #expect(WeightDial.majorEvery(step: 2.5) == 10 && WeightDial.majorEvery(step: 1) == 5 && WeightDial.majorEvery(step: 5) == 20)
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
        // 重量尺：從 50 kg 往左捲兩格（停在第 22 格），次數從 3 加到 5
        let (_, panelService, panelSet) = try session()
        let step = RoundingSteps.step(equipment: .barbell, unit: .kg, defaults: UserDefaults(suiteName: "WeightDialTests.steps")!)
        let center = WeightDial.index(nearest: 50, step: step, in: WeightDial.indices(step: step, range: WeightDial.range(allowsNegative: false)))
        panelSet.weightKg = WeightDial.value(index: center + 2, step: step)
        let reps = SetPanel.layout(logType: .weight, equipment: .barbell, weightStep: step).secondary[0]
        panelSet.reps = Int(SetPanel.moved(SetPanel.moved(3, by: 1, field: reps), by: 1, field: reps))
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
