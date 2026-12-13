import Foundation

/// 訓練畫面的「目前的動作」（CHANGE_21 §1-1）：展開面板的那一個動作，其他的縮成一列。
/// - 使用者點了某個動作（chosen）就是它；
/// - 沒有點過時跟著「下一組」（WorkoutSession.nextSet，和鎖定畫面的「完成這組」同一個函式）所在的動作；
/// - 全部的組都完成時，是最後完成一組的那個動作。
/// 使用者點的動作從還有沒完成的組變成全部完成，而且其他動作還有沒完成的組時，回到跟著「下一組」，
/// 所以一個動作做完就自動切到下一個還有沒完成的組的動作。純邏輯，畫面在 WorkoutEditor
nonisolated enum WorkoutFocus {
    /// 一個動作：識別碼和依順序每一組有沒有打勾
    struct Item<ID: Equatable>: Equatable {
        var id: ID
        var completed: [Bool]
    }

    /// 目前的動作；沒有任何動作時為 nil
    static func focused<ID: Equatable>(chosen: ID?, items: [Item<ID>], lastCompleted: ID?) -> ID? {
        if let chosen, items.contains(where: { $0.id == chosen }) { return chosen }
        if let next = SetLogic.nextSet(items.map(\.completed)) { return items[next.item].id }
        if let lastCompleted, items.contains(where: { $0.id == lastCompleted }) { return lastCompleted }
        return items.first?.id
    }

    /// 組的完成狀態改變之後（在面板完成、從即時動態完成、取消完成、新增或刪除一組）：
    /// 使用者點的動作從還有沒完成的組變成全部完成，而且還有其他沒完成的組時，回到跟著「下一組」（nil）；其他情況維持
    static func afterChange<ID: Equatable>(chosen: ID?, before: [Item<ID>], after: [Item<ID>]) -> ID? {
        guard let chosen,
              let old = before.first(where: { $0.id == chosen }),
              let new = after.first(where: { $0.id == chosen }) else { return chosen }
        let finishedNow = old.completed.contains(false) && !new.completed.contains(false)
        guard finishedNow, SetLogic.nextSet(after.map(\.completed)) != nil else { return chosen }
        return nil
    }
}
