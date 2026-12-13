import Foundation
import Testing
@testable import LiftLog

/// CHANGE_21 §1-1：訓練畫面目前的動作
struct WorkoutFocusTests {
    private typealias Item = WorkoutFocus.Item<String>

    @Test func followsTheNextSetUntilChosen() {
        let items = [Item(id: "臥推", completed: [true, true]), Item(id: "划船", completed: [true, false]), Item(id: "跑步機", completed: [false])]
        // 沒點過：跟著下一組（第一個沒打勾的組，和即時動態同一個 SetLogic.nextSet）
        #expect(WorkoutFocus.focused(chosen: nil, items: items, lastCompleted: nil) == "划船")
        // 點了跑步機：就是它
        #expect(WorkoutFocus.focused(chosen: "跑步機", items: items, lastCompleted: nil) == "跑步機")
        // 點的動作被移除了：回到下一組
        #expect(WorkoutFocus.focused(chosen: "深蹲", items: items, lastCompleted: nil) == "划船")
    }

    @Test func allDoneStaysOnTheLastCompleted() {
        let items = [Item(id: "臥推", completed: [true]), Item(id: "划船", completed: [true])]
        #expect(WorkoutFocus.focused(chosen: nil, items: items, lastCompleted: "臥推") == "臥推")
        #expect(WorkoutFocus.focused(chosen: nil, items: items, lastCompleted: nil) == "臥推")
        #expect(WorkoutFocus.focused(chosen: nil, items: [Item](), lastCompleted: nil) == nil)
    }

    @Test func finishingTheChosenExerciseFollowsTheNextSet() {
        let before = [Item(id: "臥推", completed: [false, false]), Item(id: "跑步機", completed: [false])]
        let after = [Item(id: "臥推", completed: [false, false]), Item(id: "跑步機", completed: [true])]
        // 點了跑步機、做完了：回到跟著下一組（臥推）
        #expect(WorkoutFocus.afterChange(chosen: "跑步機", before: before, after: after) == nil)
        #expect(WorkoutFocus.focused(chosen: nil, items: after, lastCompleted: "跑步機") == "臥推")
        // 還沒做完：維持
        let partial = [Item(id: "臥推", completed: [true, false]), Item(id: "跑步機", completed: [false])]
        #expect(WorkoutFocus.afterChange(chosen: "臥推", before: before, after: partial) == "臥推")
        // 全部都做完了：維持（沒有下一組）
        let allDone = [Item(id: "臥推", completed: [true, true]), Item(id: "跑步機", completed: [true])]
        let almost = [Item(id: "臥推", completed: [true, true]), Item(id: "跑步機", completed: [false])]
        #expect(WorkoutFocus.afterChange(chosen: "跑步機", before: almost, after: allDone) == "跑步機")
        // 本來就做完、只是改了別的動作（新增一組也算改變）：維持
        let added = [Item(id: "臥推", completed: [true, true, false]), Item(id: "跑步機", completed: [true])]
        #expect(WorkoutFocus.afterChange(chosen: "跑步機", before: allDone, after: added) == "跑步機")
        #expect(WorkoutFocus.afterChange(chosen: nil, before: before, after: after) == nil)
    }
}
