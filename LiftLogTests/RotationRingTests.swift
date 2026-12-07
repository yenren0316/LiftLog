import Foundation
import Testing
@testable import LiftLog

/// CHANGE_19 §2：「下一次」卡的輪替環。標記和以前的膠囊同一個函式（練過、下一次、之後）；
/// 預覽的下次主項（含熟悉日）和訓練狀態、建立菜單同一套函式
struct RotationRingTests {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Taipei")!
        return c
    }()

    private func date(_ month: Int, _ day: Int, _ hour: Int = 19) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    private static let squat = UUID(), deadlift = UUID(), front = UUID(), bench = UUID(), press = UUID(), pushPress = UUID()

    private var library: [PlanExercise] {
        [PlanExercise(id: Self.squat, name: "深蹲", category: .kneeDominant, tags: [.main], meRotation: 1, deRotation: 1),
         PlanExercise(id: Self.deadlift, name: "傳統硬舉", category: .hipDominant, tags: [.main], meRotation: 2, deRotation: 2),
         PlanExercise(id: Self.front, name: "前蹲舉", category: .kneeDominant, tags: [.main], meRotation: 3),
         PlanExercise(id: Self.bench, name: "臥推", category: .horizontalPush, tags: [.main], meRotation: 1, deRotation: 1),
         PlanExercise(id: Self.press, name: "肩推", category: .verticalPush, tags: [.main], meRotation: 2),
         PlanExercise(id: Self.pushPress, name: "借力推舉", category: .verticalPush, tags: [.explosive], deRotation: 2)]
    }

    private func session(_ date: Date, _ dayType: DayType?, _ id: UUID, _ category: ExerciseCategory, _ role: Role) -> PlanHistory.Session {
        PlanHistory.Session(date: date, dayType: dayType, items: [
            PlanHistory.Item(exerciseID: id, category: category, role: role,
                             sets: [SetValues(weightKg: 60, reps: 3, isCompleted: true, completedAt: date)]),
        ])
    }

    /// ME 下肢、ME 上肢、DE 下肢這一輪都練過，下一次是 DE 上肢
    private var history: PlanHistory {
        PlanHistory([
            session(date(11, 10), nil, Self.press, .verticalPush, .push),
            session(date(11, 20), .meLower, Self.squat, .kneeDominant, .maxEffort),
            session(date(11, 22), .meUpper, Self.bench, .horizontalPush, .maxEffort),
            session(date(11, 24), .deLower, Self.squat, .kneeDominant, .dynamicEffort),
        ])
    }

    @Test func nodesFollowTheRotationAndTheTrainingStatus() {
        let now = date(11, 28, 12)
        let snapshot = StatsSnapshot.make(history: history, exercises: library, now: now, calendar: calendar)
        #expect(snapshot.nextPlan.dayType == .deUpper)
        let nodes = RotationRing.nodes(next: snapshot.nextPlan.dayType, rotation: snapshot.trainingStatus.rotation)
        // 依輪替順序，ME 下肢在最上面；標記和以前的膠囊同一個函式
        #expect(nodes.map(\.dayType) == DayType.allCases)
        #expect(nodes.map(\.mark) == [.done, .done, .done, .next])
        #expect(nodes.map(\.mark) == WeekCard.rotation(next: .deUpper).map(\.mark))
        // 預覽的下次主項：傳統硬舉從來沒有完成組 → ME 下肢是熟悉日；DE 不另外處理；肩推以前做過（推）→ 不是熟悉日
        #expect(nodes.map(\.nextMain) == ["傳統硬舉・熟悉日", "肩推", "傳統硬舉", "臥推"])
        #expect(snapshot.trainingStatus.rotation.map(\.nextFamiliarization) == [true, false, false, false])
        // 和建立菜單主項格的第一個建議同一個動作
        for node in nodes {
            let main = PlanRanking.suggestedMain(for: node.dayType, exercises: history.withLastDates(library), history: history, now: now)
            #expect(node.nextMain.hasPrefix(main?.name ?? "—"), "\(node.dayType)")
            #expect(snapshot.trainingStatus.rotation.first { $0.dayType == node.dayType }?.nextMain == main?.name)
        }
    }

    @Test func familiarizationEndsOnceTheMainHasACompletedSet() {
        let now = date(12, 3, 12)  // 傳統硬舉 11/30 的完成組已經超過 48 小時
        let done = PlanHistory(history.sessions + [session(date(11, 30), .deUpper, Self.deadlift, .hipDominant, .lowerAssist)])
        let snapshot = StatsSnapshot.make(history: done, exercises: library, now: now, calendar: calendar)
        let row = snapshot.trainingStatus.rotation.first { $0.dayType == .meLower }
        #expect(row?.nextMain == "傳統硬舉" && row?.nextFamiliarization == false)
        // 新的一輪：下一次是 ME 下肢，環上沒有練過的
        let nodes = RotationRing.nodes(next: snapshot.nextPlan.dayType, rotation: snapshot.trainingStatus.rotation)
        #expect(snapshot.nextPlan.dayType == .meLower)
        #expect(nodes.map(\.mark) == [.next, .upcoming, .upcoming, .upcoming])
        #expect(nodes.first?.nextMain == "傳統硬舉")
    }

    @Test func progressAndPosition() {
        #expect(DayType.allCases.map(RotationRing.progress(next:)) == [0, 0.25, 0.5, 0.75])
        #expect(RotationRing.position(next: .meLower) == "這一輪第 1 / 4 個")
        #expect(RotationRing.position(next: .deUpper) == "這一輪第 4 / 4 個")
        // 沒有主項的候選：「—」
        let empty = RotationRing.nodes(next: .meLower, rotation: [])
        #expect(empty.allSatisfy { $0.nextMain == "—" })
    }
}
