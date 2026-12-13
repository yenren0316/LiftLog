import SwiftUI
import SwiftData

/// 輸入中的文字（避免輸入「42.」時被格式化掉小數點）
@Observable
final class SetDrafts {
    var texts: [FieldID: String] = [:]
}

extension WorkoutEditor where Footer == EmptyView {
    /// 沒有 footer（編輯過去的訓練）
    init(session: WorkoutSession, openAddOnAppear: Bool = false, onAutoOpenedAdd: @escaping () -> Void = {},
         @ViewBuilder header: () -> Header) {
        self.init(session: session, openAddOnAppear: openAddOnAppear, onAutoOpenedAdd: onAutoOpenedAdd,
                  header: header, footer: { EmptyView() })
    }
}

/// 一列組的推導資訊
struct SetRowInfo: Identifiable {
    var set: SetRecord
    var number: String
    var previous: SetValues?
    /// 「上一次」那次訓練的日期（CHANGE_21 §3）
    var previousDate: Date?
    var placeholder: SetValues?
    var id: UUID { self.set.id }
}

/// 訓練內容的編輯器：訓練中畫面與歷史訓練詳情共用。footer 放在最後一個動作和「新增動作」下面
struct WorkoutEditor<Header: View, Footer: View>: View {
    let session: WorkoutSession
    /// 一出現就打開「新增動作」（自由選動作）；打開後呼叫 onAutoOpenedAdd
    var openAddOnAppear = false
    var onAutoOpenedAdd: () -> Void = {}
    @ViewBuilder var header: Header
    @ViewBuilder var footer: Footer

    @Environment(\.modelContext) private var context
    /// 訓練畫面才有（目前的動作、點的圓點）；編輯過去的訓練沒有用到
    @Environment(WorkoutCoordinator.self) private var coordinator: WorkoutCoordinator?
    @AppStorage(WeightUnit.storageKey) private var unit: WeightUnit = .kg
    @State private var drafts = SetDrafts()
    @FocusState private var focus: FieldID?
    /// 面板上點了已完成的組時，改了還沒按「更新」的值（CHANGE_21 §1-2：按了「更新第 N 組」才寫進去）
    @State private var staged: (set: UUID, values: SetValues)?

    @State private var addingExercise = false
    @State private var replacing: SessionExercise?
    @State private var confirmReplace: SessionExercise?
    @State private var confirmRemove: SessionExercise?
    @State private var editingNote: SessionExercise?
    @State private var noteText = ""
    @State private var detailExercise: Exercise?
    @State private var healthImportItem: SessionExercise?
    /// ⋯ 選單的「自訂每格重量…」
    @State private var customStepExercise: Exercise?
    @State private var scrollTarget: UUID?

    var body: some View {
        // 進行中的訓練（CHANGE_21 §1）：目前的動作是完整的面板，其他的縮成一列；編輯過去的訓練是每一組的表格
        let active = session.isActive ? session.orderedItems.filter { $0.exercise != nil } : []
        let flags = focusItems(active)
        let focusedID = session.isActive ? focusedItemID(active, flags: flags) : nil
        ScrollViewReader { proxy in
            List {
                Section { header }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))

                ForEach(session.orderedItems) { item in
                    if let exercise = item.exercise {
                        if session.isActive {
                            activeSection(item, exercise: exercise, isFocused: item.id == focusedID, items: active)
                        } else {
                            exerciseSection(item, exercise: exercise)
                        }
                    }
                }

                Section {
                    Button { addingExercise = true } label: {
                        Label("新增動作", systemImage: "plus")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .listRowBackground(Theme.card)
                }

                if Footer.self != EmptyView.self {
                    Section { footer }
                        .listRowBackground(Color.clear)
                }
            }
            .listSectionSpacing(16)
            .environment(\.defaultMinListRowHeight, 32)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: scrollTarget) { _, target in
                guard let target else { return }
                withAnimation { proxy.scrollTo(target, anchor: .top) }
                scrollTarget = nil
            }
            // 一個動作的組都完成了：回到跟著「下一組」，切到下一個還有沒完成的組的動作（WorkoutFocus）
            .onChange(of: flags) { old, new in
                guard let coordinator else { return }
                coordinator.focusedItemID = WorkoutFocus.afterChange(chosen: coordinator.focusedItemID, before: old, after: new)
            }
            // 目前的動作換了：面板回到那個動作的下一組，捲到它的位置（原位展開，不移到最上面）
            .onChange(of: focusedID) { _, id in
                coordinator?.selectedSetID = nil
                staged = nil
                if let id { scrollTarget = id }
            }
            .onAppear {
                // 打開訓練畫面時，目前的動作不是第一個就捲到它
                if let focusedID, focusedID != active.first?.id { proxy.scrollTo(focusedID, anchor: .top) }
            }
        }
        .screenBackground()
        .task(id: openAddOnAppear) {
            guard openAddOnAppear else { return }
            // 等訓練畫面（或編輯畫面）出現後再開 sheet
            try? await Task.sleep(for: .milliseconds(500))
            addingExercise = true
            onAutoOpenedAdd()
        }
        #if DEBUG
        // 開發用：-openAddExercise YES 打開新增動作、-openReplace YES 打開第一個動作的換動作
        .task {
            let defaults = UserDefaults.standard
            guard defaults.bool(forKey: "openAddExercise") || defaults.bool(forKey: "openReplace") else { return }
            // 等訓練畫面（或編輯畫面）出現後再開 sheet
            try? await Task.sleep(for: .seconds(1))
            if defaults.bool(forKey: "openAddExercise") { addingExercise = true }
            if defaults.bool(forKey: "openReplace") { replacing = session.orderedItems.first }
        }
        #endif
        .sheet(isPresented: $addingExercise) {
            AddExercisesSheet(alreadyAdded: Set(session.items.compactMap { $0.exercise?.id })) { exercises in
                // 角色依動作判定
                let items = withAnimation(.tap) { exercises.map { WorkoutActions.add($0, to: session, in: context) } }
                scrollTarget = items.last?.id
            }
        }
        .sheet(item: $replacing) { item in
            ReplaceExerciseSheet(item: item) { exercise, role in
                clearDrafts(item)
                withAnimation(.tap) { WorkoutActions.replace(item, with: exercise, role: role, in: context) }
            }
        }
        .sheet(item: $healthImportItem) { item in
            HealthImportSheet { workout in applyHealth(workout, to: item) }
        }
        .sheet(item: $detailExercise) { ExerciseInfoSheet(exercise: $0) }
        .alert("換動作？", isPresented: isPresented($confirmReplace)) {
            Button("換動作") { replacing = confirmReplace; confirmReplace = nil }
            Button("取消", role: .cancel) { confirmReplace = nil }
        } message: {
            Text("已完成的組會一起改到新動作。")
        }
        .alert("移除「\(confirmRemove?.exercise?.name ?? "")」？", isPresented: isPresented($confirmRemove)) {
            Button("移除", role: .destructive) {
                if let item = confirmRemove { withAnimation(.tap) { WorkoutActions.remove(item, in: context) } }
                confirmRemove = nil
            }
            Button("取消", role: .cancel) { confirmRemove = nil }
        } message: {
            Text("這個動作已完成的組也會一起刪除。")
        }
        .alert("備註", isPresented: isPresented($editingNote)) {
            TextField("例如：一邊、做到沒力", text: $noteText)
            Button("儲存") {
                editingNote?.note = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
                WorkoutActions.save(context)
                editingNote = nil
            }
            Button("取消", role: .cancel) { editingNote = nil }
        }
        .weightStepCustomAlert(isPresented: isPresented($customStepExercise), unit: unit) { value in
            customStepExercise?.setWeightStep(value, unit: unit)
            WorkoutActions.save(context)
            customStepExercise = nil
        }
    }

    // MARK: - 動作卡片

    @ViewBuilder
    private func exerciseSection(_ item: SessionExercise, exercise: Exercise) -> some View {
        let rows = rowInfos(item)
        let logType = exercise.logType
        Section {
            HStack {
                Button { detailExercise = exercise } label: {
                    HStack(spacing: 6) {
                        Text(exercise.name).font(.title3.bold()).foregroundStyle(Theme.accent)
                        // 只顯示這次的角色，不顯示動作庫的主、單、爆標籤（CHANGE_10 §0-7）
                        RoleBadge(role: item.role)
                    }
                }
                .buttonStyle(.pressable)
                Spacer()
                cardMenu(item, exercise: exercise)
            }
            .id(item.id)

            AdviceLine(advice: item.advice(unit: unit))

            if !item.note.isEmpty {
                Text(item.note).font(.subheadline).foregroundStyle(Theme.textSecondary)
            }

            SetHeaderRow(logType: logType, unilateral: exercise.tags.contains(.unilateral),
                         unit: unit, equipment: exercise.equipment)

            ForEach(rows) { row in
                SetRow(
                    set: row.set,
                    number: row.number,
                    previous: row.previous,
                    previousDate: row.previousDate,
                    placeholder: row.placeholder,
                    logType: logType,
                    unit: unit,
                    text: { binding(row.set, $0) },
                    focus: $focus,
                    allowsNegative: SetLogic.allowsNegativeLoad(logType: logType, equipment: exercise.equipment),
                    fieldIdentifier: "\(exercise.name)-\(row.number)",
                    onToggle: { toggle(row) },
                    onKind: { kind in
                        row.set.kind = kind
                        WorkoutActions.save(context)
                    },
                    onDelete: { delete(row.set) }
                )
                .listRowBackground(row.set.isCompleted ? Theme.done.opacity(0.18) : Theme.card)
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button("刪除", systemImage: "trash", role: .destructive) { delete(row.set) }
                }
            }

            Button { withAnimation(.tap) { _ = WorkoutActions.addSet(to: item, in: context) } } label: {
                Label("新增一組", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background(Theme.field, in: .capsule)
            }
            .buttonStyle(.pressable)
        }
        .listRowBackground(Theme.card)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
    }

    /// 動作卡片右上角的 ⋯。shownSet：訓練畫面面板上的那一組，可以改種類（CHANGE_21：表格的組號選單拿掉了）
    private func cardMenu(_ item: SessionExercise, exercise: Exercise, shownSet: (set: SetRecord, number: String)? = nil) -> some View {
        let items = session.orderedItems
        let index = items.firstIndex { $0 === item } ?? 0
        return Menu {
            if let shown = shownSet, exercise.logType != .cardio {
                Picker("第 \(shown.number) 組是", selection: Binding(get: { shown.set.kind }, set: { kind in
                    withAnimation(.tap) { shown.set.kind = kind }
                    WorkoutActions.save(context)
                })) {
                    ForEach(SetKind.allCases) { Text("\($0.title)組").tag($0) }
                }
                .pickerStyle(.menu)
            }
            // 每格重量（CHANGE_21 §5-1）：有重量的動作才有
            if exercise.logType != .cardio {
                Menu {
                    WeightStepPicker(current: exercise.weightStep(unit: unit), unit: unit, inMenu: true) { value in
                        exercise.setWeightStep(value, unit: unit)
                        WorkoutActions.save(context)
                    } custom: { customStepExercise = exercise }
                } label: {
                    Label("每格重量", systemImage: "ruler")
                    Text(WeightStepPicker.text(exercise.weightStep(unit: unit), unit: unit))
                }
            }
            if exercise.logType == .cardio && HealthWorkouts.isAvailable {
                Button("從 Apple Watch 帶入", systemImage: "applewatch") { healthImportItem = item }
            }
            Button("換動作", systemImage: "arrow.triangle.2.circlepath") {
                if item.completedSets.isEmpty { replacing = item } else { confirmReplace = item }
            }
            Button("加備註", systemImage: "note.text") {
                noteText = item.note
                editingNote = item
            }
            Button("上移", systemImage: "arrow.up") { withAnimation(.tap) { WorkoutActions.move(item, by: -1, in: context) } }
                .disabled(index == 0)
            Button("下移", systemImage: "arrow.down") { withAnimation(.tap) { WorkoutActions.move(item, by: 1, in: context) } }
                .disabled(index == items.count - 1)
            Button("移除", systemImage: "trash", role: .destructive) {
                if item.completedSets.isEmpty {
                    withAnimation(.tap) { WorkoutActions.remove(item, in: context) }
                } else {
                    confirmRemove = item
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.title3)
                .frame(width: 44, height: 36)
                .contentShape(.rect)
        }
        .accessibilityLabel("動作選單")
    }

    // MARK: - 進行中的訓練（CHANGE_21 §1）

    /// 目前的動作和它的面板；其他的動作縮成一列，點一下變成目前的動作
    @ViewBuilder
    private func activeSection(_ item: SessionExercise, exercise: Exercise, isFocused: Bool, items: [SessionExercise]) -> some View {
        if isFocused {
            let rows = rowInfos(item)
            let shown = shownRow(item, rows: rows)
            Section {
                HStack {
                    Button { detailExercise = exercise } label: {
                        HStack(spacing: 6) {
                            Text(exercise.name).font(.title3.bold()).foregroundStyle(Theme.accent)
                            RoleBadge(role: item.role)
                        }
                    }
                    .buttonStyle(.pressable)
                    Spacer()
                    cardMenu(item, exercise: exercise, shownSet: shown.map { ($0.row.set, $0.row.number) })
                }
                .id(item.id)

                AdviceLine(advice: item.advice(unit: unit))

                if !item.note.isEmpty {
                    Text(item.note).font(.subheadline).foregroundStyle(Theme.textSecondary)
                }

                panel(item, exercise: exercise, rows: rows, shown: shown, items: items)
                    .listRowSeparator(.hidden)
            }
            .listRowBackground(Theme.card)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
        } else {
            Section {
                TapListRow { focus(on: item) } label: {
                    CollapsedExerciseRow(name: exercise.name, role: item.role, summary: summary(item, logType: exercise.logType),
                                         completed: item.orderedSets.map(\.isCompleted))
                }
                .id(item.id)
                .accessibilityIdentifier("collapsedExercise")
            }
        }
    }

    /// 面板現在這一組：點了圓點就是那一組，沒有點就是這個動作的下一組（WorkoutSession.nextSet，和即時動態同一個函式）；
    /// 這個動作的組都完成、也沒有點圓點時為 nil
    private func shownRow(_ item: SessionExercise, rows: [SetRowInfo]) -> (row: SetRowInfo, mode: CurrentSetPanel.Mode)? {
        let next = session.nextSet(in: item)?.set
        if let id = coordinator?.selectedSetID, let row = rows.first(where: { $0.set.id == id }) {
            return (row, row.set.isCompleted ? .done : row.set === next ? .next : .upcoming)
        }
        return rows.first { $0.set === next }.map { ($0, .next) }
    }

    private func panel(_ item: SessionExercise, exercise: Exercise, rows: [SetRowInfo],
                       shown: (row: SetRowInfo, mode: CurrentSetPanel.Mode)?, items: [SessionExercise]) -> some View {
        let set = shown?.row.set
        let values: SetValues = {
            guard let shown else { return SetValues() }
            if shown.mode == .done {
                return staged.flatMap { $0.set == shown.row.set.id ? $0.values : nil } ?? shown.row.set.values
            }
            return SetLogic.resolved(entered: shown.row.set.values, placeholder: shown.row.placeholder)
        }()
        let next = items.firstIndex { $0 === item }.flatMap { $0 + 1 < items.count ? items[$0 + 1] : nil }
        return CurrentSetPanel(
            number: shown?.row.number ?? "",
            mode: shown?.mode ?? .allDone,
            dots: rows.map { CurrentSetPanel.Dot(id: $0.set.id, label: $0.number, isDone: $0.set.isCompleted, isShown: $0.set === set) },
            previous: shown?.row.previous.flatMap { previous in
                LastTime.text(previous, date: shown?.row.previousDate, logType: exercise.logType, unit: unit, place: .column)
            },
            upNext: next.flatMap { next in
                next.exercise.map { nextExercise in
                    CurrentSetPanel.UpNext(name: nextExercise.name, detail: summary(next, logType: nextExercise.logType),
                                           open: { focus(on: next) })
                }
            },
            layout: SetPanel.layout(logType: exercise.logType, equipment: exercise.equipment,
                                    weightStep: exercise.weightStep(unit: unit)),
            values: values,
            logType: exercise.logType,
            equipment: exercise.equipment,
            unilateral: exercise.tags.contains(.unilateral),
            unit: unit,
            canComplete: SetLogic.canComplete(values, logType: exercise.logType, equipment: exercise.equipment),
            select: { id in select(id, in: item) },
            addSet: { withAnimation(.tap) { _ = WorkoutActions.addSet(to: item, copyingLast: true, in: context) } },
            setValue: { field, value in
                guard let shown else { return }
                if shown.mode == .done {
                    staged = (shown.row.set.id, SetPanel.setting(field, to: value, in: values, unit: unit))
                } else {
                    // 和以前在表格裡輸入一樣寫進那一組（即時動態跟著顯示）
                    WorkoutActions.update(shown.row.set, to: SetPanel.setting(field, to: value, in: shown.row.set.values, unit: unit),
                                          in: context)
                }
            },
            complete: {
                guard let shown else { return }
                if shown.mode == .done {
                    WorkoutActions.update(shown.row.set, to: values, in: context)
                    backToNextSet()
                } else {
                    completeFromPanel(shown.row.set)
                }
            },
            uncomplete: {
                guard let set else { return }
                withAnimation(.tap) { WorkoutActions.uncomplete(set, in: context) }
                backToNextSet()
            },
            delete: {
                guard let set else { return }
                backToNextSet()
                withAnimation(.tap) { WorkoutActions.delete(set, in: context) }
            }
        )
    }

    /// 「5 組・上次 25 kg」（跑步機只有上次）：縮起來的動作列和「接下來」
    private func summary(_ item: SessionExercise, logType: LogType) -> String {
        let count = logType == .cardio ? nil : "\(item.sets.count) 組"
        return [count, item.advice(unit: unit).weightText].compactMap { $0 }.joined(separator: "・")
    }

    /// 點了縮起來的動作或「接下來」：它變成目前的動作，面板是它的下一組
    private func focus(on item: SessionExercise) {
        dismissKeyboard()
        withAnimation(.tap) {
            coordinator?.focusedItemID = item.id
            coordinator?.selectedSetID = nil
        }
        staged = nil
    }

    /// 點了圓點：面板切到那一組（下一組的圓點就是回到「下一組」）
    private func select(_ id: UUID, in item: SessionExercise) {
        dismissKeyboard()
        let next = session.nextSet(in: item)?.set.id
        withAnimation(.tap) { coordinator?.selectedSetID = id == next ? nil : id }
        staged = nil
    }

    /// 完成、更新、取消或刪除之後，面板回到「下一組」
    private func backToNextSet() {
        dismissKeyboard()
        withAnimation(.tap) { coordinator?.selectedSetID = nil }
        staged = nil
    }

    /// 「完成第 N 組」：和即時動態的「完成這組」同一個函式（沿用灰字預填，還有下一組時開始休息倒數）
    private func completeFromPanel(_ set: SetRecord) {
        dismissKeyboard()
        guard withAnimation(.tap, { WorkoutService.shared.complete(set) }) else { return }
        backToNextSet()
    }

    /// 每個動作每一組有沒有打勾（WorkoutFocus）
    private func focusItems(_ items: [SessionExercise]) -> [WorkoutFocus.Item<UUID>] {
        items.map { WorkoutFocus.Item(id: $0.id, completed: $0.orderedSets.map(\.isCompleted)) }
    }

    /// 目前的動作：點了的那個；沒有就是下一組所在的動作；全部完成時是最後完成一組的動作
    private func focusedItemID(_ items: [SessionExercise], flags: [WorkoutFocus.Item<UUID>]) -> UUID? {
        let lastCompleted = items
            .compactMap { item in item.sets.compactMap(\.completedAt).max().map { (item.id, $0) } }
            .max { $0.1 < $1.1 }?.0
        return WorkoutFocus.focused(chosen: coordinator?.focusedItemID, items: flags, lastCompleted: lastCompleted)
    }

    // MARK: - 推導

    /// 每一組的組號、上一次、預填值
    private func rowInfos(_ item: SessionExercise) -> [SetRowInfo] {
        var normalCount = 0
        return item.setHints().map { hint in
            if hint.set.kind == .normal { normalCount += 1 }
            return SetRowInfo(set: hint.set, number: hint.set.kind.badge(number: normalCount),
                              previous: hint.previous, previousDate: hint.previousDate, placeholder: hint.placeholder)
        }
    }

    // MARK: - 動作

    private func toggle(_ row: SetRowInfo) -> Bool {
        let set = row.set
        if set.isCompleted {
            WorkoutActions.uncomplete(set, in: context)
            return true
        }
        // 和即時動態的「完成這組」同一個函式（CHANGE_16 §1）：沿用灰字預填，進行中的訓練接著開始休息倒數
        guard WorkoutService.shared.complete(set) else { return false }
        clearDrafts(set)
        if focus?.set == set.id { focus = nil }
        return true
    }

    private func delete(_ set: SetRecord) {
        clearDrafts(set)
        withAnimation(.tap) { WorkoutActions.delete(set, in: context) }
    }

    private func applyHealth(_ workout: TreadmillWorkout, to item: SessionExercise) {
        let target = item.orderedSets.first { !$0.isCompleted } ?? WorkoutActions.addSet(to: item, in: context)
        target.minutes = workout.minutes
        target.speed = workout.speedKmh
        target.healthWorkoutID = workout.id
        if workout.isRunning && item.note.isEmpty { item.note = "跑步" }
        clearDrafts(target)
        WorkoutActions.save(context)
    }

    // MARK: - 欄位

    private func binding(_ set: SetRecord, _ field: SetField) -> Binding<String> {
        let id = FieldID(set: set.id, field: field)
        let unit = unit
        return Binding {
            drafts.texts[id] ?? Self.format(set, field, unit: unit)
        } set: { text in
            drafts.texts[id] = text
            Self.write(text, to: set, field, unit: unit)
            WorkoutActions.save(context)
        }
    }

    /// 重量欄以目前單位顯示與輸入，存檔一律換算成 kg
    private static func format(_ set: SetRecord, _ field: SetField, unit: WeightUnit) -> String {
        switch field {
        case .weight: set.weightKg.map { unit.format(kg: $0) } ?? ""
        case .reps: set.reps.map(String.init) ?? ""
        case .seconds: set.seconds.map(Units.number) ?? ""
        case .incline: set.incline.map(Units.number) ?? ""
        case .speed: set.speed.map(Units.number) ?? ""
        case .minutes: set.minutes.map(Units.number) ?? ""
        }
    }

    private static func write(_ text: String, to set: SetRecord, _ field: SetField, unit: WeightUnit) {
        let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        let number = Double(trimmed)
        switch field {
        case .weight: set.weightKg = number.map(unit.toKg)
        case .reps: set.reps = Int(trimmed)
        case .seconds: set.seconds = number
        case .incline: set.incline = number
        case .speed: set.speed = number
        case .minutes: set.minutes = number
        }
    }

    private func clearDrafts(_ set: SetRecord) {
        for field in SetField.allCases { drafts.texts[FieldID(set: set.id, field: field)] = nil }
    }

    private func clearDrafts(_ item: SessionExercise) {
        item.sets.forEach(clearDrafts)
    }

    private func isPresented<T>(_ binding: Binding<T?>) -> Binding<Bool> {
        Binding(get: { binding.wrappedValue != nil }, set: { if !$0 { binding.wrappedValue = nil } })
    }
}

/// 動作卡片的預設參數：「8 組 × 2 下・休息 45–60 秒」，DE 速度主項加上建議重量，ME 和 DE（爆）加上提示；
/// ME 主項是新動作時是熟悉日（CHANGE_18 §3，和建立菜單同一個 SlotAdvice）
private struct AdviceLine: View {
    var advice: SlotAdvice

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(advice.prescription.summary)
                .foregroundStyle(Theme.textSecondary)
            if advice.prescription.fixedReps != nil, let weight = advice.weightText {
                Text(weight).foregroundStyle(Theme.textSecondary)
            }
            if let tip = advice.prescription.tip {
                Label(tip, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
            }
        }
        .font(.footnote)
    }
}

/// 動作卡片標題旁的角色標記
struct RoleBadge: View {
    var role: Role

    var body: some View {
        Text(role.title)
            .font(.caption.weight(.bold))
            .foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .overlay(Capsule().stroke(Theme.separator, lineWidth: 1))
    }
}

/// 進行中的訓練裡縮起來的動作（CHANGE_21 §1-1）：名稱、角色、「5 組・上次 25 kg」和每一組完成了沒有的小圓點。
/// 整列點一下變成目前的動作（TapListRow）
struct CollapsedExerciseRow: View {
    var name: String
    var role: Role
    var summary: String
    var completed: [Bool]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(name).font(.headline).lineLimit(1)
                RoleBadge(role: role)
                Spacer(minLength: 8)
                HStack(spacing: 4) {
                    ForEach(Array(completed.enumerated()), id: \.offset) { _, done in
                        Circle()
                            .fill(done ? Theme.done : Theme.field)
                            .frame(width: 8, height: 8)
                    }
                }
            }
            if !summary.isEmpty {
                Text(summary).font(.footnote).foregroundStyle(Theme.textSecondary).lineLimit(1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name)，\(role.title)，\(summary)")
        .accessibilityValue("完成 \(completed.filter { $0 }.count)／\(completed.count) 組")
        .accessibilityAddTraits(.isButton)
    }
}
