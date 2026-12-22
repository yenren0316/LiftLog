import Foundation
import SwiftData
import Testing
@testable import LiftLog

/// CHANGE_22 §1：主項格的替代——器材被占用時改做的動作。保留日型和主項的角色，不改變建議、也不打亂輪替
@MainActor
struct SubstituteTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func day(_ daysAgo: Double) -> Date { now.addingTimeInterval(-daysAgo * 86_400) }

    /// seed 加上動作庫的輪替，和 App 全新安裝時一樣
    private func library() throws -> [PlanExercise] {
        let context = ModelContext(try ModelContainer(for: LiftLogStore.schema,
                                                      configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
        try BackupService.restore(try #require(try SeedImporter.bundled()), into: context)
        let all = try context.fetch(FetchDescriptor<Exercise>())
        ConjugateLibrary.apply(to: all)
        return all.map { PlanExercise($0) }
    }

    private func session(_ daysAgo: Double, _ dayType: DayType, _ main: PlanExercise, _ role: Role) -> PlanHistory.Session {
        PlanHistory.Session(date: day(daysAgo), dayType: dayType, items: [
            PlanHistory.Item(exerciseID: main.id, category: main.category, tags: main.tags, role: role,
                             sets: [SetValues(weightKg: 20, reps: 3, isCompleted: true, completedAt: day(daysAgo))]),
        ])
    }

    private func candidates(_ slot: Slot, _ dayType: DayType, _ all: [PlanExercise], _ history: PlanHistory = PlanHistory([])) -> RankedCandidates {
        PlanRanking.candidates(for: slot, dayType: dayType, exercises: history.withLastDates(all), history: history, now: now)
    }

    @Test func deUpperOffersNonRotationExplosivesAfterTheRotation() throws {
        let all = try library()
        let ranked = candidates(.dynamicEffort, .deUpper, all)
        #expect(ranked.items.map(\.exercise.name) == ["臥推", "借力推舉", "爆發划船"])
        #expect(Set(ranked.substitutes.map(\.exercise.name)) == Set(LibraryAdditions.explosiveUpper))
        #expect(ranked.all.count == 7)
        // 核心分類的「爆」（單手壺鈴擺盪）和封存的（拋沙包）不列入
        #expect(candidates(.dynamicEffort, .deLower, all).substitutes.isEmpty)
        // 其他格子沒有替代，新的「爆」動作也不進拉、推
        for slot in [Slot.pull, .push] {
            let other = candidates(slot, .deUpper, all)
            #expect(other.substitutes.isEmpty)
            #expect(!other.items.contains { $0.exercise.has(.explosive) })
        }
    }

    @Test func taggedCustomExercisesBecomeSubstitutes() throws {
        let press = PlanExercise(id: UUID(), name: "自訂臥推", category: .horizontalPush, tags: [.main])
        let toss = PlanExercise(id: UUID(), name: "自訂爆發", category: .verticalPush, tags: [.explosive])
        let all = try library() + [press, toss]
        #expect(candidates(.maxEffort, .meUpper, all).substitutes.map(\.id) == [press.id])
        #expect(candidates(.maxEffort, .meLower, all).substitutes.isEmpty)
        #expect(candidates(.dynamicEffort, .deUpper, all).substitutes.contains { $0.id == toss.id })
    }

    @Test func aSubstituteKeepsTheDayTypeButNotTheRotationPosition() throws {
        let all = try library()
        func named(_ name: String) throws -> PlanExercise { try #require(all.first { $0.name == name }) }
        // 上次在輪替表裡的是臥推，之後那次槓鈴被占用、改做壺鈴：下一個還是借力推舉，不是從第 1 個重來
        let history = PlanHistory([
            session(3, .deUpper, try named("單手壺鈴借力推舉"), .dynamicEffort),
            session(10, .deUpper, try named("臥推"), .dynamicEffort),
        ])
        let ranked = candidates(.dynamicEffort, .deUpper, all, history)
        #expect(ranked.items.first?.exercise.name == "借力推舉")
        #expect(ranked.reason == "輪替的下一個（上次：臥推）")
        // 日型照樣往下走；剛做過的替代排到替代的最後
        #expect(PlanDefaults.dayType(history) == .meLower)
        #expect(ranked.substitutes.last?.exercise.name == "單手壺鈴借力推舉")
    }

    @Test func aSubstituteIsNeverTheSuggestion() throws {
        let all = try library()
        // 輪替表三個都在 48 小時內：照舊建議最久沒練的那一個，不會跳到替代
        let history = PlanHistory(try ["臥推", "借力推舉", "爆發划船"].enumerated().map { index, name in
            session(1.8 - Double(index) * 0.5, .deUpper, try #require(all.first { $0.name == name }), .dynamicEffort)
        })
        let main = PlanRanking.suggestedMain(for: .deUpper, exercises: history.withLastDates(all), history: history, now: now)
        #expect(main?.name == "臥推")
    }

    @Test func pickingASubstituteKeepsTheRoleAndRebuildsPullOrPush() throws {
        let all = try library()
        func id(_ name: String) throws -> UUID { try #require(all.first { $0.name == name }).id }
        var menu = PlanMenu(answers: PlanAnswers(dayType: .deUpper, count: 3, cardio: false), exercises: all,
                            history: PlanHistory([]), now: now)
        menu.pick(try id("單手壺鈴借力推舉"), for: .dynamicEffort)
        #expect(menu.states[0].selected?.name == "單手壺鈴借力推舉")
        #expect(menu.selection.first?.role == .dynamicEffort)
        #expect(menu.states.map(\.slot) == [.dynamicEffort, .pull, .core])
        // 替代是拉的動作時，「拉」一樣換成「推」
        menu.pick(try id("地雷管爆發划船"), for: .dynamicEffort)
        #expect(menu.states.map(\.slot) == [.dynamicEffort, .push, .core])
    }
}
