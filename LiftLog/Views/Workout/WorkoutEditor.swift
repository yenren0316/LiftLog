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
    /// 「上一次」來自其他角色時的角色
    var previousRole: Role?
    var placeholder: SetValues?
    var id: UUID { self.set.id }
}

/// 訓練內容的編輯器：訓練中畫面與歷史訓練詳情共用。footer 放在最後一個動作和「新增動作」下面
struct WorkoutEditor<Header: View, Footer: View>: View {
    let session: WorkoutSession
    /// 一出現就打開「新增動作」（自由選動作）；打開後呼叫 onAutoOpenedAdd
    var openAddOnAppear = false
    var onAutoOpenedAdd: () -> Void = {}
    /// 在這個畫面打勾完成一組之後（表格的 ✓ 和「完成第 N 組」）。訓練畫面用來換成休息畫面（CHANGE_20 §4）
    var onCompleted: () -> Void = {}
    @ViewBuilder var header: Header
    @ViewBuilder var footer: Footer

    @Environment(\.modelContext) private var context
    @AppStorage(WeightUnit.storageKey) private var unit: WeightUnit = .kg
    @State private var drafts = SetDrafts()
    @FocusState private var focus: FieldID?

    @State private var addingExercise = false
    @State private var replacing: SessionExercise?
    @State private var confirmReplace: SessionExercise?
    @State private var confirmRemove: SessionExercise?
    @State private var editingNote: SessionExercise?
    @State private var noteText = ""
    @State private var detailExercise: Exercise?
    @State private var healthImportItem: SessionExercise?
    @State private var scrollTarget: UUID?

    var body: some View {
        ScrollViewReader { proxy in
            List {
                Section { header }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))

                ForEach(session.orderedItems) { item in
                    if let exercise = item.exercise {
                        exerciseSection(item, exercise: exercise)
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

            if let current = currentRow(item, rows: rows, exercise: exercise) {
                currentSetPanel(current, item: item, exercise: exercise)
            }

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
                    previousRole: row.previousRole,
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

            Button { withAnimation(.tap) { WorkoutActions.addSet(to: item, in: context) } } label: {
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

    private func cardMenu(_ item: SessionExercise, exercise: Exercise) -> some View {
        let items = session.orderedItems
        let index = items.firstIndex { $0 === item } ?? 0
        return Menu {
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
    }

    // MARK: - 目前這組（CHANGE_19 §3）

    /// 目前這組在這張卡片裡時（進行中的訓練、重量型或輔助型）：那一列
    private func currentRow(_ item: SessionExercise, rows: [SetRowInfo], exercise: Exercise) -> SetRowInfo? {
        guard session.isActive, exercise.logType == .weight || exercise.logType == .assisted,
              let current = session.currentSet, current.item === item else { return nil }
        return rows.first { $0.set === current.set }
    }

    private func currentSetPanel(_ row: SetRowInfo, item: SessionExercise, exercise: Exercise) -> some View {
        let set = row.set
        let resolved = SetLogic.resolved(entered: set.values, placeholder: row.placeholder)
        let rows = rowInfos(item)
        let items = session.orderedItems.filter { $0.exercise != nil }
        let next = items.firstIndex { $0 === item }.flatMap { $0 + 1 < items.count ? items[$0 + 1] : nil }
        return CurrentSetPanel(
            number: row.number,
            dots: rows.map { info in
                CurrentSetPanel.Dot(id: info.set.id, label: info.number,
                                    state: info.set.isCompleted ? .done : info.set === set ? .current : .upcoming)
            },
            previous: row.previous.map { previous in
                SetFormat.short(previous, logType: exercise.logType, unit: unit)
                    + (row.previousRole.map { "・\($0.shortTitle)" } ?? "")
            },
            upNext: next.map { next in
                CurrentSetPanel.UpNext(
                    name: next.exercise?.name ?? "",
                    detail: (["\(next.sets.count) 組"] + [next.advice(unit: unit).weightText].compactMap { $0 }).joined(separator: "・"),
                    open: { scrollTarget = next.id })
            },
            weightKg: resolved.weightKg,
            weightIsPlaceholder: set.weightKg == nil,
            reps: resolved.reps,
            repsIsPlaceholder: set.reps == nil,
            unit: unit,
            step: RoundingSteps.step(equipment: exercise.equipment, unit: unit),
            allowsNegative: SetLogic.allowsNegativeLoad(logType: exercise.logType, equipment: exercise.equipment),
            isAssisted: exercise.logType == .assisted,
            unilateral: exercise.tags.contains(.unilateral),
            canComplete: SetLogic.canComplete(resolved, logType: exercise.logType, equipment: exercise.equipment),
            setWeightKg: { kg in
                // 和在表格裡輸入一樣寫進那一組；表格的輸入中文字清掉，才會顯示新的值
                clearDrafts(set)
                set.weightKg = kg
                WorkoutActions.save(context)
            },
            setReps: { reps in
                clearDrafts(set)
                set.reps = reps
                WorkoutActions.save(context)
            },
            complete: {
                withAnimation(.tap) { _ = toggle(row) }
                // 這個動作的組都做完了：捲到下一個動作（目前這組移到那張卡片）
                if let next = session.currentSet?.item, next !== item { scrollTarget = next.id }
            }
        )
        .listRowSeparator(.hidden)
    }

    // MARK: - 推導

    /// 每一組的組號、上一次、預填值
    private func rowInfos(_ item: SessionExercise) -> [SetRowInfo] {
        var normalCount = 0
        return item.setHints().map { hint in
            if hint.set.kind == .normal { normalCount += 1 }
            return SetRowInfo(set: hint.set, number: hint.set.kind.badge(number: normalCount),
                              previous: hint.previous, previousRole: hint.previousRole, placeholder: hint.placeholder)
        }
    }

    // MARK: - 動作

    private func toggle(_ row: SetRowInfo) -> Bool {
        let set = row.set
        if set.isCompleted {
            set.isCompleted = false
            set.completedAt = nil
            WorkoutActions.save(context)
            return true
        }
        // 和即時動態的「完成這組」同一個函式（CHANGE_16 §1）：沿用灰字預填，進行中的訓練接著開始休息倒數
        guard WorkoutService.shared.complete(set) else { return false }
        clearDrafts(set)
        if focus?.set == set.id { focus = nil }
        onCompleted()
        return true
    }

    private func delete(_ set: SetRecord) {
        clearDrafts(set)
        withAnimation(.tap) { WorkoutActions.delete(set, in: context) }
    }

    private func applyHealth(_ workout: TreadmillWorkout, to item: SessionExercise) {
        let target = item.orderedSets.first { !$0.isCompleted } ?? {
            WorkoutActions.addSet(to: item, in: context)
            return item.orderedSets.last!
        }()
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
