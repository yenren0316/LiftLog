import SwiftUI
import SwiftData

/// 打開建立菜單；answers 為 nil 時用預設答案；backfill 有值時是補登（建立已結束的訓練，預設的日期和時間）
struct PlanRequest: Identifiable {
    let id = UUID()
    var answers: PlanAnswers?
    var backfill: DateInterval?
}

/// 建立菜單（CHANGE_15 §2：一個畫面，取代「三個問題 → 選動作」兩步）。
/// 最上面是日型（旁邊的 Menu 換成其他三個），下面一列是動作數和跑步機，中間每一格一列（角色、建議的動作、原因、處方），
/// 點一格用 Menu 換候選；最下面固定「開始訓練」，照建議的話打開就能直接開始。
/// 預設值、格子、建議和候選都是原本的函式（PlanDefaults、PlanRanking、SlotAdvice），狀態在 PlanMenu。
/// 補登也用這個畫面：最上面多一張日期和時間的卡片，主要按鈕是「補登這次訓練」
struct PlanSheet: View {
    var request: PlanRequest

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(WorkoutLauncher.self) private var launcher
    @Query(sort: \Exercise.name) private var allExercises: [Exercise]
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil }) private var endedSessions: [WorkoutSession]

    /// 打開時建立一次快照（PlanMenu 裡的紀錄和動作），畫面開著時不會變
    @State private var menu: PlanMenu?
    // 補登的日期、開始和結束時間
    @State private var day = Date.now
    @State private var start = Date.now
    @State private var end = Date.now

    private var isBackfill: Bool { request.backfill != nil }

    /// 補登的時間；結束沒有晚於開始時為 nil
    private var backfillInterval: DateInterval? {
        let s = SessionTimeEdit.combine(day: day, time: start), e = SessionTimeEdit.combine(day: day, time: end)
        return e > s ? DateInterval(start: s, end: e) : nil
    }

    var body: some View {
        NavigationStack {
            Group {
                if let menu {
                    PlanMenuContent(menu: Binding(get: { menu }, set: { self.menu = $0 }), timeCard: isBackfill ? timeCard : nil,
                                    primaryTitle: isBackfill ? "補登這次訓練" : "開始訓練",
                                    isEnabled: !isBackfill || backfillInterval != nil,
                                    onStart: startPlan, onFree: startFree)
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .screenBackground()
            .navigationTitle(isBackfill ? "補登訓練" : "建立菜單")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // 左上角是系統的關閉按鈕，也可以往下拖關閉
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                        .accessibilityIdentifier("closePlan")
                }
            }
        }
        .launchConfirmation(launcher, origin: .plan, context: context)
        .task {
            guard menu == nil else { return }
            var answers = request.answers
            #if DEBUG
            // 開發用：-planAnswers deUpper,2,1 指定日型、動作數、跑步機
            let parts = UserDefaults.standard.string(forKey: "planAnswers")?.split(separator: ",") ?? []
            if parts.count == 3, let dayType = DayType(rawValue: String(parts[0])), let count = Int(parts[1]) {
                answers = PlanAnswers(dayType: dayType, count: count, cardio: parts[2] == "1")
            }
            #endif
            if let backfill = request.backfill {
                day = backfill.start
                start = backfill.start
                end = backfill.end
            }
            // 「現在」和最近一次完成組的時間跟「下一次」卡同一套（AppClock、PlanHistory.withLastDates）
            let history = PlanHistory(sessions: endedSessions)
            menu = PlanMenu(answers: answers, exercises: history.withLastDates(allExercises.map { PlanExercise($0) }),
                            history: history, now: AppClock.now)
        }
    }

    /// 補登：日期、開始時間、結束時間（結束必須晚於開始）
    private var timeCard: AnyView {
        AnyView(VStack(alignment: .leading, spacing: 12) {
            timeRow("日期") { DatePicker("日期", selection: $day, in: ...Date.now, displayedComponents: .date) }
            timeRow("開始時間") { DatePicker("開始時間", selection: $start, displayedComponents: .hourAndMinute) }
            timeRow("結束時間") { DatePicker("結束時間", selection: $end, displayedComponents: .hourAndMinute) }
            if backfillInterval == nil {
                Text.warning("結束時間必須晚於開始時間").font(.footnote)
            }
            Text("補登的訓練是已經結束的訓練：沒有休息計時、即時動態，也不會影響進行中的訓練。")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
        }
        .card(padding: Metrics.cardPadding))
    }

    private func timeRow(_ title: String, @ViewBuilder picker: () -> some View) -> some View {
        HStack {
            Text(title).foregroundStyle(Theme.textSecondary)
            Spacer()
            picker().labelsHidden()
        }
    }

    /// 「開始訓練」／「補登這次訓練」：依格子的順序，每個動作的角色就是格子的角色
    private func startPlan() {
        guard let menu, !isBackfill || backfillInterval != nil, let request = WorkoutLauncher.Request.plan(menu.selection, exercises: allExercises,
                                                                    dayType: menu.answers.dayType,
                                                                    backfill: isBackfill ? backfillInterval : nil)
        else { return }
        launcher.start(request, context: context)
    }

    /// 「不照建議，自由選動作」：建立一次沒有日型的訓練，直接打開新增動作
    private func startFree() {
        guard !isBackfill || backfillInterval != nil else { return }
        launcher.start(.init(openAdd: true, backfill: isBackfill ? backfillInterval : nil, origin: .plan), context: context)
    }
}

/// 建立菜單的內容：日型、動作數和跑步機、每一格、自由選動作；最下面固定主要按鈕。
/// 換日型、換候選、改動作數時 selection 觸覺（CHANGE_15 §4；打開時不震）
private struct PlanMenuContent: View {
    @Binding var menu: PlanMenu
    var timeCard: AnyView?
    var primaryTitle: String
    var isEnabled: Bool
    var onStart: () -> Void
    var onFree: () -> Void

    var body: some View {
        let states = menu.states
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let timeCard { timeCard }
                dayTypeKeys
                HStack(spacing: 10) {
                    countKeys
                    Toggle("跑步機 \(Prescription.cardioMinutes) 分",
                           isOn: Binding(get: { menu.answers.cardio }, set: { on in withAnimation(.tap) { menu.setCardio(on) } }))
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .tint(Theme.switchOn)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 52)
                        .background(Theme.card, in: .rect(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.separator))
                        .accessibilityIdentifier("planCardio")
                }

                // 每一格各自一張卡片（CHANGE_20 §2）
                VStack(spacing: 10) {
                    ForEach(Array(states.enumerated()), id: \.element.slot) { index, state in
                        SlotRow(state: state, logs: state.selected.map { menu.history.logs(for: $0.id) } ?? [], index: index) { id in
                            withAnimation(.tap) { menu.pick(id, for: state.slot) }
                        }
                    }
                }

                Button("不照建議，自由選動作", action: onFree)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .buttonStyle(.pressable)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .padding(16)
            .animation(.tap, value: states.map(\.slot))
        }
        // 主要按鈕固定在最下面；捲到下面的內容由系統的邊緣效果淡出（iOS 26 的 safeAreaBar）
        .safeAreaBar(edge: .bottom) {
            PrimaryButton(title: primaryTitle, isEnabled: isEnabled && states.contains { $0.selected != nil }, action: onStart)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .accessibilityIdentifier("planStart")
        }
        .sensoryFeedback(.selection, trigger: menu.answers.dayType)
        .sensoryFeedback(.selection, trigger: menu.answers.count)
        .sensoryFeedback(.selection, trigger: menu.picks)
    }

    /// 日型（CHANGE_20 §2）：四個日型並排的按鈕，選到的是強調色的實體按鈕，「下一次」的日型下面有小字「下一次」。
    /// 換了全部格子重新計算（CHANGE_15 §2 是大字的日型和「換日型」的 Menu）
    private var dayTypeKeys: some View {
        let next = PlanDefaults.dayType(menu.history)
        return HStack(spacing: 8) {
            ForEach(DayType.allCases) { dayType in
                let selected = dayType == menu.answers.dayType
                let words = dayType.title.split(separator: " ").map(String.init)
                Button { withAnimation(.tap) { menu.setDayType(dayType) } } label: {
                    VStack(spacing: 1) {
                        Text(words.first ?? "").font(.caption.weight(.heavy)).fontDesign(.rounded)
                        Text(words.last ?? "").font(.headline)
                        Text("下一次").font(.caption2).opacity(dayType == next ? 0.85 : 0)
                    }
                    .foregroundStyle(selected ? Theme.onAccent : Theme.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .background(selected ? Theme.accent : Theme.card, in: .rect(cornerRadius: Metrics.buttonRadius, style: .continuous))
                    .overlay {
                        if !selected {
                            RoundedRectangle(cornerRadius: Metrics.buttonRadius, style: .continuous).stroke(Theme.separator)
                        }
                    }
                }
                .buttonStyle(.tactile(prominent: selected))
                .accessibilityLabel(dayType.title)
                .accessibilityValue(dayType == next ? "下一次" : "")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("dayType-\(dayType.rawValue)")
            }
        }
    }

    /// 動作數（CHANGE_20 §2）：三個立體的按鍵，選到的浮起來（主要文字色的底、下面一條陰影）
    private var countKeys: some View {
        HStack(spacing: 4) {
            ForEach(PlanAnswers.countOptions, id: \.self) { count in
                let selected = count == menu.answers.count
                Button { withAnimation(.tap) { menu.setCount(count) } } label: {
                    Text("\(count) 個")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(selected ? Theme.background : Theme.textPrimary)
                        .frame(width: 52, height: 40)
                        // 陰影只在底上（加在整個按鈕上時字也有一道灰色的影子）
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Theme.textPrimary)
                                    .shadow(color: Theme.textSecondary, radius: 0, y: 3)
                            }
                        }
                }
                .buttonStyle(.pressable)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("planCount-\(count)")
            }
        }
        .padding(4)
        .padding(.bottom, 2)
        .background(Theme.card, in: .rect(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.separator))
    }
}

/// 一格一張卡片（CHANGE_20 §2）：角色、選定的動作（主項大字）、小字的原因、處方（和安全提示），右邊是「換」的圖示。
/// 點整張卡用系統的 Menu 列出全部候選（CHANGE_22 §2），第一個是建議，每個候選下面一行小字（器材，加上建議的原因或幾天前）；
/// 主項格有替代時分成「輪替建議」和「器材被占用時的替代」兩段（CHANGE_22 §1）；有氧固定是跑步機，不能換
private struct SlotRow: View {
    var state: PlanRanking.SlotState
    /// 選定動作的歷次紀錄（建議重量用）
    var logs: [ExerciseLog]
    var index: Int
    var onPick: (UUID) -> Void

    @AppStorage(WeightUnit.storageKey) private var unit: WeightUnit = .kg

    private var candidates: [PlanCandidate] { state.candidates.items }
    private var substitutes: [PlanCandidate] { state.candidates.substitutes }

    var body: some View {
        if state.slot != .cardio, state.candidates.all.count > 1 {
            Menu {
                if substitutes.isEmpty {
                    options(candidates, suggestsFirst: true)
                } else {
                    Section("輪替建議") { options(candidates, suggestsFirst: true) }
                    Section("器材被占用時的替代") { options(substitutes, suggestsFirst: false) }
                }
            } label: {
                label(showsChevron: true)
            }
            .menuStyle(.button)
            .buttonStyle(.tapCard)
            .accessibilityIdentifier("planSlot-\(index)")
        } else {
            label(showsChevron: false)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
                .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).stroke(Theme.separator.opacity(0.6)))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("planSlot-\(index)")
        }
    }

    /// 系統的選單項目：第一個 Text 是名稱、第二個是小字，Image 是目前選的勾勾
    private func options(_ list: [PlanCandidate], suggestsFirst: Bool) -> some View {
        ForEach(Array(list.enumerated()), id: \.element.id) { index, candidate in
            Button { onPick(candidate.id) } label: {
                Text(candidate.exercise.name)
                Text(PlanMenu.menuNote(for: candidate, isSuggestion: suggestsFirst && index == 0, reason: state.candidates.reason))
                if candidate.id == state.selected?.id { Image(systemName: "checkmark") }
            }
        }
    }

    private var isMain: Bool { state.slot == .maxEffort || state.slot == .dynamicEffort }

    /// 「換」的圖示在右上角（只有角色和名稱那兩行讓開它），原因、處方和安全提示用整張卡的寬度
    private func label(showsChevron: Bool) -> some View {
        let reserve: CGFloat = showsChevron ? 56 : 0
        return VStack(alignment: .leading, spacing: 4) {
            Text(state.slot.title)
                .font(.footnote.weight(.bold))
                .foregroundStyle(Theme.textSecondary)
                .padding(.trailing, reserve)
            if let selected = state.selected {
                Text(selected.name)
                    .font(isMain ? .title2.weight(.heavy) : .title3.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.trailing, reserve)
                reason(selected)
                let advice = SlotAdvice.make(role: state.slot.role, exercise: selected, logs: logs, unit: unit)
                Text(advice.line)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                if let tip = advice.prescription.tip {
                    Label(tip, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.warning)
                }
            } else {
                Text("沒有符合的動作，這一格會略過")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            if showsChevron {
                // 「換」的圖示；整張卡都能點（CHANGE_20 §2）
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Theme.field, in: .rect(cornerRadius: Metrics.buttonRadius, style: .continuous))
                    .accessibilityHidden(true)
            }
        }
        .padding(Metrics.cardPadding)
    }

    /// 選的是建議（第一個）：「建議」和原因（強調色）；換過的：幾天前（中性色）
    @ViewBuilder
    private func reason(_ selected: PlanExercise) -> some View {
        if let first = candidates.first, first.id == selected.id {
            HStack(spacing: 6) {
                AccentChip(text: "建議")
                if let reason = state.candidates.reason {
                    Text(reason).font(.footnote).foregroundStyle(Theme.accent)
                }
            }
        } else if let candidate = state.candidates.all.first(where: { $0.id == selected.id }) {
            Text(PlanMenu.note(for: candidate, isSuggestion: false, reason: nil))
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
        }
    }
}
