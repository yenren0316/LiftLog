import SwiftUI
import SwiftData

/// 第 1 層「今天」：只回答「下一次該練什麼？」——「下一次」卡和「本週」卡（CHANGE_13 §2）。
/// 標題是系統的大標題（§2-5；CHANGE_15 §1 起和齒輪同一列），右上角的齒輪打開設定的 sheet（§1）。統計都從 StatsCache 讀，body 裡不掃描訓練紀錄
struct TodayView: View {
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
                    NextCardView(content: NextCard.content(
                        active: session.map { NextCard.Active(dayType: $0.dayType, title: $0.title, startedAt: $0.startedAt) },
                        answers: snapshot.nextPlan, main: snapshot.suggestedMain, mainLogs: snapshot.suggestedMainLogs,
                        reason: snapshot.nextReason, unit: unit, now: snapshot.now),
                                 ring: RotationRing.nodes(next: snapshot.nextPlan.dayType, rotation: snapshot.trainingStatus.rotation),
                                 sequence: NextCard.sequence(snapshot.nextSequence)
                    ) {
                        // 有進行中的訓練：打開訓練畫面；沒有：帶著預設答案進入建立菜單（WorkoutLauncher）
                        if session != nil {
                            coordinator.isExpanded = true
                        } else {
                            launcher.requestPlan(snapshot.nextPlan, context: context)
                        }
                    }
                    WeekCardView(regions: snapshot.dayRegions, now: snapshot.now,
                                 week: snapshot.trainingStatus.thisWeek, reminder: snapshot.weekReminder) {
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
                    Button("設定", systemImage: "gearshape") { coordinator.showingSettings = true }
                }
            }
        }
    }
}

/// 「下一次」卡（CHANGE_19 §2）：最上面是輪替環（環的中間是「下一次」和日型），點其他日型在環下面預覽它的下次主項；
/// 下面是主項一行、動作數一行、全寬的實體按鈕「開始」。有進行中的訓練時改成「進行中」、日型和訓練名稱、經過時間、「繼續」。
/// 環上的日型是按鈕，所以卡片本身不再是一個大按鈕（CHANGE_13 起整張卡可點）：開始和繼續只在按鈕上，
/// 按鈕的無障礙標籤念出整張卡的內容
private struct NextCardView: View {
    var content: NextCard.Content
    var ring: [RotationRing.Node]
    /// 照建議開始時的動作順序（CHANGE_20 §1）
    var sequence: String
    var onOpen: () -> Void

    @State private var preview: DayType?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            switch content {
            case let .next(dayType, main, volume):
                RotationRingView(nodes: ring, next: dayType, selected: $preview)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 6)
                if let node = ring.first(where: { $0.dayType == preview }) {
                    RotationPreview(node: node)
                        .padding(.bottom, 6)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                mainBlock(main)
                Text(sequence.isEmpty ? volume : "\(volume)・\(sequence)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                PrimaryButton(title: "開始", action: onOpen)
                    .padding(.top, 10)
                    .accessibilityLabel("下一次，\(dayType.title)，\(main.text)，\(volume)，開始")
                    .accessibilityIdentifier("nextCard")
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
        .card(padding: 16)
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSecondary)
    }

    private func title(_ active: NextCard.Active) -> String {
        active.title.isEmpty ? "訓練" : active.title
    }

    /// 小字「主項」、大字的主項（強調色，建議值）和熟悉日或建議重量；下面是「建議」膠囊和原因（CHANGE_20 §1）。
    /// 建議主項和建議重量用強調色（CHANGE_13 §3）
    private func mainBlock(_ main: NextCard.MainLine) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("主項").font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(main.name ?? "—")
                    .font(.title.weight(.heavy))
                    .foregroundStyle(main.name == nil ? Theme.textSecondary : Theme.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let detail = main.detail {
                    Text(detail)
                        .font(.headline)
                        .foregroundStyle(main.detailIsSuggestion ? Theme.accent : Theme.textPrimary)
                        .lineLimit(1)
                }
            }
            if let reason = main.reason {
                HStack(spacing: 6) {
                    AccentChip(text: "建議")
                    Text(reason).font(.footnote).foregroundStyle(Theme.accent).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// 「本週」卡：「N 天・N 組」（和訓練狀態的本週同一份數字）、點點日曆（最右邊一欄是本週，CHANGE_14 §1）和圖例、
/// 很久沒練的分類提醒（輪替的四個膠囊在 CHANGE_19 §2 換成「下一次」卡的輪替環）。整張卡點一下打開「訓練狀態」浮窗；日曆的格子本身不能點
private struct WeekCardView: View {
    var regions: [Date: DayRegion]
    var now: Date
    var week: TrainingStatus.Period
    var reminder: WeekCard.Reminder?
    var onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 12) {
                // 標題和數字用同一個字級（CHANGE_20 §1，照設計提案）
                HStack(alignment: .firstTextBaseline) {
                    Text("本週").font(.headline)
                    Spacer()
                    Text("\(week.days) 天・\(week.sets) 組").font(.headline.monospacedDigit()).fontDesign(.rounded)
                }
                VStack(alignment: .leading, spacing: 8) {
                    WeekCalendar(regions: regions, now: now)
                    RegionLegend(style: .cells)
                }
                if let reminder {
                    Label(reminder.text, systemImage: "exclamationmark.circle")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.warning)
                }
            }
            .padding(16)
        }
        .buttonStyle(.tapCard)
        .accessibilityIdentifier("weekCard")
        .accessibilityHint("打開訓練狀態")
    }
}

/// 點點日曆（CHANGE_14 §1）：每一欄是一週，由上到下是週一到週日，最右邊一欄是本週。
/// 欄數是卡片寬度放得下的週數（格子 14 pt、間距 3 pt，至少 12 週）；上方在每個月第一個週一那一欄標月份
private struct WeekCalendar: View {
    var regions: [Date: DayRegion]
    var now: Date

    /// 格子的大小（12～14 pt）：首頁要一個畫面放得下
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
/// 系統「不以顏色區分」開啟時格子裡不放字（太小），圖例裡有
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
