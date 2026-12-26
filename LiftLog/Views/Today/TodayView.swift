import Foundation
import SwiftUI
import SwiftData

/// 第 1 層「今天」：只回答「下一次該練什麼？」——「下一次」卡和「本週」卡（CHANGE_13 §2）。
/// 標題是系統的大標題（§2-5；CHANGE_15 §1 起和齒輪同一列），右上角的齒輪打開設定的 sheet（§1）。統計都從 StatsCache 讀，body 裡不掃描訓練紀錄
struct TodayView: View {
    /// 齒輪是設定的 sheet 展開的來源（CHANGE_24 §3，RootView 呈現 sheet）
    var settingsZoom: Namespace.ID

    @Environment(\.modelContext) private var context
    @Environment(WorkoutCoordinator.self) private var coordinator
    @Environment(WorkoutLauncher.self) private var launcher
    @Environment(StatsCache.self) private var stats
    @AppStorage(WeightUnit.storageKey) private var unit: WeightUnit = .kg
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt == nil }) private var active: [WorkoutSession]

    var body: some View {
        let snapshot = stats.snapshot
        let session = active.first
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if session == nil && stats.computedAt == nil {
                        ProgressView().frame(maxWidth: .infinity)
                    } else if session == nil && !snapshot.hasAvailableExercises {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("先準備訓練動作").font(.title2.bold())
                            Text("到動作庫按 ＋ 新增動作，或從「已封存」恢復動作。")
                                .foregroundStyle(Theme.textSecondary)
                            PrimaryButton(title: "前往動作庫") { coordinator.tab = .library }
                                .accessibilityIdentifier("openLibrary")
                        }
                        .card(padding: Metrics.cardPadding)
                    } else {
                        NextCardView(content: NextCard.content(
                            active: session.map { NextCard.Active(dayType: $0.dayType, title: $0.title, startedAt: $0.startedAt) },
                            snapshot: snapshot, unit: unit),
                            ring: RotationRing.nodes(next: snapshot.nextPlan.dayType, rotation: snapshot.trainingStatus.rotation),
                            sequence: NextCard.sequence(snapshot.nextSequence)
                        ) {
                            if session != nil {
                                coordinator.isExpanded = true
                            } else {
                                launcher.requestPlan(snapshot.nextPlan, context: context)
                            }
                        }
                        .id(session?.id)
                    }
                    WeekCardView(snapshot: snapshot) {
                        coordinator.showingTrainingStatus = true
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .screenBackground()
            .navigationTitle("今天")
            // 大字的標題和右上角的齒輪在同一列（CHANGE_15 §1）
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("設定", systemImage: "gearshape") {
                        coordinator.settingsZoomsFromGear = true
                        coordinator.showingSettings = true
                    }
                }
                .matchedTransitionSource(id: ZoomSource.settings, in: settingsZoom)
            }
        }
    }
}

/// 先看主項、處方和實際動作數，再按需要展開順序、推薦原因及其他日型。預覽不會改變菜單。
private struct NextCardView: View {
    var content: NextCard.Content
    var ring: [RotationRing.Node]
    /// 照建議開始時的動作順序（CHANGE_20 §1）
    var sequence: String
    var onOpen: () -> Void

    @State private var preview: DayType?
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            switch content {
            case let .next(dayType, main, volume):
                caption("下一次 ・ \(dayType.title)")
                mainBlock(main)
                if !volume.isEmpty { caption(volume) }
                PrimaryButton(title: "查看菜單", action: onOpen)
                    .padding(.vertical, 10)
                    .accessibilityLabel(["下一次", dayType.title, main.name == nil ? "尚無建議主項" : main.text,
                                         volume, "查看菜單"].filter { !$0.isEmpty }.joined(separator: "，"))
                    .accessibilityIdentifier("nextCard")
                Divider().overlay(Theme.separator)
                details(dayType, reason: main.reason)
            case let .active(active):
                caption("進行中")
                Text(active.dayType?.title ?? title(active)).font(.title.bold()).lineLimit(1)
                // 沒有日型（自由選動作）時，名稱已經是大字
                if active.dayType != nil {
                    Text(title(active)).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                Label { ElapsedTimeText(since: active.startedAt) } icon: { Image(systemName: "timer") }
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                PrimaryButton(title: "繼續", action: onOpen)
                    .padding(.top, 10)
                    .accessibilityLabel("進行中，\(active.dayType?.title ?? title(active))，繼續")
                    .accessibilityIdentifier("nextCard")
            }
        }
        .card(padding: Metrics.cardPadding)
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSecondary)
    }

    private func title(_ active: NextCard.Active) -> String {
        active.title.isEmpty ? "訓練" : active.title
    }

    @ViewBuilder private func mainBlock(_ main: NextCard.MainLine) -> some View {
        if let name = main.name {
            let heading = Text(name).font(.largeTitle.weight(.heavy)).foregroundStyle(Theme.textPrimary)
            if let detail = main.detail {
                let prescription = Group {
                    if main.detailIsSuggestion {
                        AccentChip(text: detail, font: .headline)
                    } else {
                        Text(detail).font(.headline).foregroundStyle(Theme.textPrimary)
                    }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        heading
                        prescription
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        heading
                        prescription
                    }
                }
                .accessibilityElement(children: .combine)
            } else {
                heading
            }
        } else {
            Text("尚無建議主項").font(.title2.bold())
            caption("可在菜單換日型，或自由選動作。")
        }
    }

    @ViewBuilder private func details(_ dayType: DayType, reason: String?) -> some View {
        Button {
            withAnimation(.tap) {
                expanded.toggle()
                preview = nil
            }
        } label: {
            HStack {
                Label("菜單細節與輪替", systemImage: "arrow.triangle.2.circlepath")
                Spacer()
                Image(systemName: expanded ? "chevron.up" : "chevron.down")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.textPrimary)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel("菜單細節與輪替")
        .accessibilityValue(expanded ? "已展開" : "已收合")
        .accessibilityIdentifier("planDetails")
        if expanded {
            if !sequence.isEmpty { Text(sequence).font(.subheadline.weight(.semibold)) }
            if let reason { caption(reason) }
            RotationRingView(nodes: ring, next: dayType, selected: $preview)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            if let node = ring.first(where: { $0.dayType == preview }) {
                RotationPreview(node: node)
            }
        }
    }
}

/// 只畫算進每週目標的七天。所有訓練的部位與日期在「訓練狀態」的完整日曆。
private struct WeekCardView: View {
    var snapshot: StatsSnapshot
    var onOpen: () -> Void
    @AppStorage(WeeklyGoal.goalKey) private var storedGoal = 0

    var body: some View {
        let week = snapshot.trainingStatus.thisWeek
        let goal = WeeklyGoal.goal(stored: storedGoal, automatic: snapshot.automaticWeeklyGoal)
        let days = WeekCard.weeks(regions: snapshot.countedDays, now: snapshot.now, count: 1).first?.days ?? []
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("本週").font(.headline)
                    Spacer()
                    Label("訓練狀態", systemImage: "calendar").font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                Text("\(week.days) / \(goal) 天・\(week.sets) 組")
                    .font(.title2.bold().monospacedDigit()).fontDesign(.rounded)
                if snapshot.hasCompletedSets {
                    HStack(spacing: 0) {
                        ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                            weekday(day, index: index)
                        }
                    }
                } else {
                    Text("完成第一次訓練後，這裡會顯示每週進度。")
                        .font(.subheadline).foregroundStyle(Theme.textSecondary)
                }
                if let reminder = snapshot.weekReminder {
                    Label(reminder.text, systemImage: "exclamationmark.circle")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.warning)
                }
            }
            .padding(Metrics.cardPadding)
        }
        .buttonStyle(.tapCard)
        .accessibilityIdentifier("weekCard")
        .accessibilityHint("查看訓練日曆和輪替狀態")
    }

    private func weekday(_ day: WeekCard.Day, index: Int) -> some View {
        VStack(spacing: 8) {
            Text(["一", "二", "三", "四", "五", "六", "日"][index])
                .font(.caption.weight(.semibold))
                .foregroundStyle(day.isToday ? Theme.textPrimary : Theme.textSecondary)
            CalendarCell(day: day, size: 24)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(day.date.formatted(.dateTime.weekday(.wide)))，\(day.region?.title ?? (day.isFuture ? "尚未到" : "未計入"))")
    }
}

/// 點點日曆（CHANGE_14 §1）：每一欄是一週，由上到下是週一到週日，最右邊一欄是本週。
/// 欄數是卡片寬度放得下的週數（格子 14 pt、間距 3 pt，至少 12 週）；上方在每個月第一個週一那一欄標月份
struct WeekCalendar: View {
    var regions: [Date: DayRegion]
    var now: Date

    /// 完整日曆的格子大小（12～14 pt）
    static let cell: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            let layout = WeekCard.Grid.layout(width: geo.size.width, cell: Self.cell)
            let weeks = WeekCard.weeks(regions: regions, now: now, count: layout.weeks)
            VStack(alignment: .leading, spacing: WeekCard.Grid.monthRow - WeekCard.Grid.monthLabel) {
                monthLabels(weeks, cell: layout.cell)
                HStack(alignment: .top, spacing: WeekCard.Grid.gap) {
                    ForEach(weeks) { week in
                        VStack(spacing: WeekCard.Grid.gap) {
                            ForEach(week.days) { CalendarCell(day: $0, size: layout.cell) }
                        }
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("近 \(layout.weeks) 週的訓練日曆")
            .accessibilityIdentifier("trainingCalendar")
        }
        .frame(height: WeekCard.Grid.monthRow + WeekCard.Grid.height(cell: Self.cell))
    }

    /// 月份標在那個月第一個週一的那一欄；最右邊一欄的字靠右對齊，不超出日曆
    private func monthLabels(_ weeks: [WeekCard.Week], cell: CGFloat) -> some View {
        HStack(spacing: WeekCard.Grid.gap) {
            ForEach(weeks) { week in
                Text(week.month ?? "")
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize()
                    .frame(width: cell, height: WeekCard.Grid.monthLabel,
                           alignment: week.id == weeks.last?.id ? .trailing : .leading)
            }
        }
    }
}

/// 日曆的一格：有完成組的日子依部位上色（全身沿對角線兩色、有氧與其他中性灰），沒練的日子 field，
/// 本週今天之後只畫外框；今天在格子外面一圈主要文字色的外框（不用強調色）。
/// 首頁的七格不加字，部位由 VoiceOver 讀出，完整日曆另有圖例。
private struct CalendarCell: View {
    var day: WeekCard.Day
    var size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size / 4)
        Group {
            if day.isFuture {
                shape.strokeBorder(Theme.field, lineWidth: 1.5)
            } else if let region = day.region {
                shape.fill(region.fill)
            } else {
                shape.fill(Theme.field)
            }
        }
        .frame(width: size, height: size)
        .overlay {
            if day.isToday {
                RoundedRectangle(cornerRadius: size / 4 + 2)
                    .strokeBorder(Theme.textPrimary, lineWidth: 1.5)
                    .padding(-2.5)
            }
        }
    }
}
