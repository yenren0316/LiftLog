import Foundation
import SwiftData
import Testing
@testable import LiftLog

/// CHANGE_21 §5-1：每個動作的每格重量。預設和設定頁的進位一樣（現有的動作不變）；改了之後重量尺、−／＋、
/// DE 建議重量、強度換算表都跟著改；包含在備份裡
@MainActor
struct WeightStepTests {
    private func defaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "WeightStepTests.\(UUID().uuidString)"))
    }

    @Test func defaultsFollowTheRoundingSettings() throws {
        let d = try defaults()
        let bench = Exercise(name: "臥推", category: .horizontalPush, equipment: .barbell)
        let row = Exercise(name: "啞鈴划船", category: .horizontalPull, equipment: .dumbbell)
        // 沒設：槓鈴 2.5 kg／5 lb，其他 1 kg／2.5 lb（和 CHANGE_21 以前一樣）
        #expect(bench.weightStepKg == nil && bench.weightStepLbs == nil)
        #expect(bench.weightStep(unit: .kg, defaults: d) == 2.5 && bench.weightStep(unit: .lbs, defaults: d) == 5)
        #expect(row.weightStep(unit: .kg, defaults: d) == 1 && row.weightStep(unit: .lbs, defaults: d) == 2.5)
        // 設定頁改了進位：沒設的動作跟著改
        d.set(2.0, forKey: RoundingSteps.barbellKgKey)
        #expect(bench.weightStep(unit: .kg, defaults: d) == 2)
        // 選項
        #expect(RoundingSteps.choices(unit: .kg) == [0.5, 1, 1.25, 2, 2.5, 5])
        #expect(RoundingSteps.choices(unit: .lbs) == [1, 2.5, 5, 10])
    }

    @Test func settingAStepStoresOnlyWhatDiffers() throws {
        let d = try defaults()
        let bench = Exercise(name: "臥推", category: .horizontalPush, equipment: .barbell)
        bench.setWeightStep(1, unit: .kg, defaults: d)
        #expect(bench.weightStepKg == 1 && bench.weightStep(unit: .kg, defaults: d) == 1)
        // lbs 分開存
        #expect(bench.weightStepLbs == nil && bench.weightStep(unit: .lbs, defaults: d) == 5)
        // 選回和設定頁一樣的值：存 nil，之後跟著設定頁
        bench.setWeightStep(2.5, unit: .kg, defaults: d)
        #expect(bench.weightStepKg == nil)
        bench.setWeightStep(0.25, unit: .kg, defaults: d)
        #expect(bench.weightStep(unit: .kg, defaults: d) == 0.25)
        bench.setWeightStep(nil, unit: .kg, defaults: d)
        #expect(bench.weightStepKg == nil)
    }

    /// 重量尺、−／＋（SetPanel）、DE 建議重量（SlotAdvice）、強度換算表都用同一個 weightStep
    @Test func theStepReachesEveryUse() throws {
        let bench = Exercise(name: "臥推", category: .horizontalPush, tags: [.main], equipment: .barbell)
        bench.weightStepKg = 1
        let step = bench.weightStep(unit: .kg)
        #expect(step == 1)
        // 重量尺和 −／＋
        let field = SetPanel.layout(logType: bench.logType, equipment: bench.equipment, weightStep: step).primary
        #expect(field.step == 1 && SetPanel.moved(60, by: 1, field: field) == 61)
        #expect(SetPanel.stepLabel(field, up: true, unit: .kg) == "加 1 kg")
        // DE 建議重量：估算 1RM 100 的 60% = 60；每格 1 kg 時 61.x 這種也能出現（每格 2.5 只會是 2.5 的倍數）
        let plan = PlanExercise(bench)
        #expect(plan.weightStepKg == 1 && plan.weightStep(unit: .kg) == 1)
        let now = Date.now
        let logs = [ExerciseLog(date: now.addingTimeInterval(-3 * 86_400), role: .maxEffort,
                                sets: [SetValues(weightKg: 92.5, reps: 3, isCompleted: true)])]
        let fine = SlotAdvice.make(role: .dynamicEffort, exercise: plan, logs: logs, unit: .kg, now: now)
        var coarsePlan = plan
        coarsePlan.weightStepKg = 5
        let coarse = SlotAdvice.make(role: .dynamicEffort, exercise: coarsePlan, logs: logs, unit: .kg, now: now)
        let fineKg = try #require(fine.speedWeightKg), coarseKg = try #require(coarse.speedWeightKg)
        #expect(fineKg.truncatingRemainder(dividingBy: 1) == 0)
        #expect(coarseKg.truncatingRemainder(dividingBy: 5) == 0)
        #expect(fineKg == IntensityTable.weightKg(percent: 60, base1RMKg: try #require(IntensityTable.estimatedBase1RMKg(
            logs.map { SessionSets(sessionID: UUID(), date: $0.date, sets: $0.sets) }, now: now)), unit: .kg, step: 1))
        // 強度換算表
        let rows = IntensityTable.rows(base1RMKg: 100, unit: .kg, step: step)
        #expect(!rows.isEmpty && rows.allSatisfy { $0.weight.truncatingRemainder(dividingBy: 1) == 0 })
    }

    @Test func theStepIsInBackups() throws {
        let source = ModelContext(try ModelContainer(for: LiftLogStore.schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
        let bench = Exercise(name: "臥推", category: .horizontalPush, equipment: .barbell)
        bench.weightStepKg = 1.25
        bench.weightStepLbs = 2.5
        let row = Exercise(name: "划船", category: .horizontalPull, equipment: .cable)
        source.insert(bench)
        source.insert(row)
        try source.save()
        let file = try BackupService.makeBackup(from: source, migrations: [], settings: .read())
        #expect(file.version == 8)
        let decoded = try BackupFile.decode(try file.encode())
        #expect(decoded.exercises.first { $0.name == "臥推" }?.weightStepKg == 1.25)

        let target = ModelContext(try ModelContainer(for: LiftLogStore.schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
        try BackupService.restore(decoded, into: target)
        let restored = try target.fetch(FetchDescriptor<Exercise>())
        let restoredBench = restored.first { $0.name == "臥推" }
        #expect(restoredBench?.weightStepKg == 1.25 && restoredBench?.weightStepLbs == 2.5)
        #expect(restored.first { $0.name == "划船" }?.weightStepKg == nil)

        // version 7 的備份沒有這兩個欄位：nil（跟著設定頁）
        var object = try #require(try JSONSerialization.jsonObject(with: try file.encode()) as? [String: Any])
        object["version"] = 7
        object["exercises"] = (object["exercises"] as? [[String: Any]])?.map { record in
            record.filter { !$0.key.hasPrefix("weightStep") }
        }
        let old = try BackupFile.decode(try JSONSerialization.data(withJSONObject: object))
        #expect(old.exercises.allSatisfy { $0.weightStepKg == nil && $0.weightStepLbs == nil })
    }
}
