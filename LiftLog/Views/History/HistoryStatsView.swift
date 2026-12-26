import Foundation
import SwiftUI
import SwiftData
import Charts

/// 歷程的「統計」（CHANGE_07 D-1）：主項和頻率直接比較，體重、跑步機與平衡先看摘要。
struct HistoryStatsView: View {
    @Environment(StatsCache.self) private var stats
    @State private var expanded: StatsDetail?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 每週目標：設定過就用設定的，沒設定過用近 12 週的平均（CHANGE_09 §1）
    @AppStorage(WeeklyGoal.goalKey) private var storedGoal = 0

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    let snapshot = stats.snapshot
                    if snapshot.hasCompletedSets {
                        MainLiftProgressCard(trends: snapshot.mainLifts, now: snapshot.now).id("mainLifts")
                        FrequencyCard(weeks: snapshot.frequencyWeeks, months: snapshot.frequencyMonths,
                                      goal: WeeklyGoal.goal(stored: storedGoal, automatic: snapshot.automaticWeeklyGoal))
                            .id("frequency")
                    } else {
                        Text("完成第一次訓練後，這裡會顯示進步幅度和訓練頻率。")
                            .foregroundStyle(Theme.textSecondary)
                            .card(padding: Metrics.cardPadding)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        BodyWeightCard(expanded: $expanded).id(StatsDetail.weight.rawValue)
                        if snapshot.weeklyCardioMinutes.contains(where: { $0 > 0 }) {
                            Divider().overlay(Theme.separator)
                            CardioCard(minutes: snapshot.weeklyCardioMinutes, now: snapshot.now, expanded: $expanded)
                                .id(StatsDetail.cardio.rawValue)
                        }
                        if snapshot.recentSets.values.contains(where: { $0 > 0 }) {
                            Divider().overlay(Theme.separator)
                            BalanceCard(balance: snapshot.balance, content: BalanceCardContent.make(snapshot), expanded: $expanded)
                                .id(StatsDetail.balance.rawValue)
                        }
                    }
                    .card(padding: Metrics.cardPadding)
                    .id("summaries")
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .onChange(of: expanded) { _, detail in
                guard let detail else { return }
                // 展開時只捲動到能看見整張卡，避免靠近底部的圖表出現在畫面外。
                withAnimation(reduceMotion ? nil : .tap) { proxy.scrollTo(detail.rawValue) }
            }
            #if DEBUG
            .debugScrollToBottom("統計", "stats", last: "summaries")
            // 開發用：-statsScrollTo cardio 捲到那張卡（截圖用）
            .task {
                if let id = UserDefaults.standard.string(forKey: "statsScrollTo") {
                    try? await Task.sleep(for: .milliseconds(400))
                    proxy.scrollTo(id, anchor: .top)
                }
            }
            #endif
        }
    }
}

/// 三個補充統計共用展開狀態，切換時收起前一張卡。收合時不建立圖表。
enum StatsDetail: String {
    case weight, cardio, balance
}

struct StatsToggle<Content: View>: View {
    var detail: StatsDetail
    @Binding var expanded: StatsDetail?
    @ViewBuilder var content: () -> Content

    var body: some View {
        let isOpen = expanded == detail
        Button {
            expanded = isOpen ? nil : detail
        } label: {
            HStack(spacing: 10) {
                content()
                Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                    .font(.caption.bold()).foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .accessibilityIdentifier("\(detail.rawValue)Summary")
        .accessibilityValue(isOpen ? "已展開" : "已收合")
    }
}

/// 主項只留一個選擇器、一張趨勢圖。想查單次紀錄時才打開選定動作的詳情。
private struct MainLiftProgressCard: View {
    var trends: [UUID: StatsSnapshot.MainLiftTrend]
    var now: Date

    @State private var focused: UUID?
    @Query(filter: #Predicate<Exercise> { !$0.isArchived }, sort: \Exercise.name) private var exercises: [Exercise]

    var body: some View {
        let order = ExerciseCategory.allCases
        let mains = exercises.filter { $0.tags.contains(.main) && trends[$0.id]?.current != nil }.sorted {
            (order.firstIndex(of: $0.category)!, $0.meRotation ?? .max) < (order.firstIndex(of: $1.category)!, $1.meRotation ?? .max)
        }
        if let exercise = mains.first(where: { $0.id == focused }) ?? mains.first, let trend = trends[exercise.id] {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("主項進步").font(.headline)
                    Spacer()
                    NavigationLink(value: exercise) {
                        Label("動作詳情", systemImage: "arrow.up.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel("查看\(exercise.name)詳情")
                    .accessibilityIdentifier("mainLiftDetail")
                }
                if mains.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(mains) { main in
                                FilterCapsule(title: main.name, isSelected: main.id == exercise.id) { focused = main.id }
                                    .accessibilityAddTraits(main.id == exercise.id ? .isSelected : [])
                            }
                        }
                    }
                    // 捲動的範圍到卡片的邊緣為止：第一個膠囊和標題對齊，放不下的在卡片裡裁掉，不會畫到卡片外面
                    .contentMargins(.horizontal, Metrics.cardPadding, for: .scrollContent)
                    .padding(.horizontal, -Metrics.cardPadding)
                    .accessibilityIdentifier("mainLiftPicker")
                } else {
                    Text(exercise.name).font(.title3.bold())
                }
                MainLiftFocus(name: exercise.name, trend: trend, now: now)
                    .id(exercise.id)
            }
            .card(padding: Metrics.cardPadding)
        }
    }
}

private struct MainLiftFocus: View {
    var name: String
    var trend: StatsSnapshot.MainLiftTrend
    var now: Date

    @AppStorage(WeightUnit.storageKey) private var unit: WeightUnit = .kg
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selected: Date?
    /// 從左到右畫出來的進度（0～1）
    @State private var revealed: CGFloat = 0

    /// 週一開始的週（和統計快照的近 12 週一致）
    private static let calendar = TrainingCount.weekCalendar()

    var body: some View {
        let weeks = Self.weekStarts(count: trend.weekly.count, now: now)
        let points = zip(weeks, trend.weekly).compactMap { week, kg in kg.map { (week: week, value: unit.fromKg($0)) } }
        let current = selected.flatMap { date in
            points.min { abs($0.week.timeIntervalSince(date)) < abs($1.week.timeIntervalSince(date)) }
        }
        // y 軸只框住這個主項的範圍（填滿的下緣是範圍的底，不拉到 0）；x 軸一律是完整的 12 週
        let values = points.map(\.value)
        let spread = max((values.max() ?? 0) - (values.min() ?? 0), 0)
        let margin = max(spread * 0.25, unit == .kg ? 2.5 : 5)
        let low = max((values.min() ?? 0) - margin, 0), high = (values.max() ?? 0) + margin
        let end = weeks.last.flatMap { Self.calendar.date(byAdding: .day, value: 6, to: $0) }
        VStack(alignment: .leading, spacing: 10) {
            Text("近 90 天最佳估算 1RM")
                .font(.subheadline).foregroundStyle(Theme.textSecondary)
            let number = HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(trend.current.map { unit.format(kg: $0) } ?? "—")
                    .font(.system(size: 40, weight: .heavy, design: .rounded).monospacedDigit())
                    .minimumScaleFactor(0.75).lineLimit(1)
                Text(unit.symbol).font(.headline).foregroundStyle(Theme.textSecondary)
            }
            if let change = trend.change {
                let amount = unit.format(kg: abs(change))
                let delta = amount == "0" ? "和 4 週前一樣" : "比 4 週前 \(change > 0 ? "+" : "−")\(amount) \(unit.symbol)"
                let comparison = Text(delta).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.textSecondary)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        number
                        Spacer(minLength: 8)
                        comparison
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        number
                        comparison
                    }
                }
            } else {
                number
            }
            if points.count >= 2 {
                Text("近 12 週・每週最佳")
                    .font(.caption).foregroundStyle(Theme.textSecondary)
                Chart {
                    ForEach(points, id: \.week) { point in
                        AreaMark(x: .value("週", point.week, unit: .weekOfYear, calendar: Self.calendar),
                                 yStart: .value("下緣", low), yEnd: .value("估算 1RM", point.value))
                            .foregroundStyle(LinearGradient(colors: [ChartEmphasis.series.opacity(0.28), ChartEmphasis.series.opacity(0)],
                                                            startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.monotone)
                        LineMark(x: .value("週", point.week, unit: .weekOfYear, calendar: Self.calendar),
                                 y: .value("估算 1RM", point.value))
                            .foregroundStyle(ChartEmphasis.series)
                            .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                            .interpolationMethod(.monotone)
                        PointMark(x: .value("週", point.week, unit: .weekOfYear, calendar: Self.calendar),
                                  y: .value("估算 1RM", point.value))
                            .foregroundStyle(ChartEmphasis.series)
                            .symbolSize(point.week == current?.week ? ChartEmphasis.selectedPointSize : ChartEmphasis.pointSize)
                    }
                    if let current {
                        RuleMark(x: .value("週", current.week, unit: .weekOfYear, calendar: Self.calendar),
                                 yStart: .value("下緣", low), yEnd: .value("上緣", high))
                            .foregroundStyle(Theme.textSecondary.opacity(0.25))
                            .annotation(position: .overlay, alignment: .top, spacing: 0,
                                        overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                                PeekLabel(text: label(current.week, current.value))
                            }
                    }
                }
                .chartYScale(domain: low...high)
                .chartXScale(domain: (weeks.first ?? now)...(end ?? now))
                .chartXAxis {
                    AxisMarks(values: .stride(by: .weekOfYear, count: 4, calendar: Self.calendar)) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.month(.defaultDigits).day())
                    }
                }
                // 只畫格線：數字在大字和浮出的標籤裡，軸上的數字會被標籤蓋住
                .chartYAxis { AxisMarks(position: .trailing) { _ in AxisGridLine() } }
                .chartPlotStyle { $0.padding(.top, 24) }
                .animation(.tap, value: current?.week)
                .chartDateSelection($selected)
                .mask(alignment: .leading) {
                    GeometryReader { geo in Rectangle().frame(width: geo.size.width * revealed) }
                }
                .frame(height: 130)
                .accessibilityIdentifier("mainLiftChart")
                .accessibilityLabel("\(name)近 12 週的估算 1RM")
                .accessibilityValue(current.map { label($0.week, $0.value) } ?? "")
            }
        }
        .onAppear { reveal() }
    }

    /// 從左到右畫出來；減少動態效果時直接顯示
    private func reveal() {
        if reduceMotion {
            revealed = 1
        } else {
            revealed = 0
            withAnimation(.easeOut(duration: 0.9)) { revealed = 1 }
        }
    }

    /// 「10/20 那週・130 kg」
    private func label(_ week: Date, _ value: Double) -> String {
        "\(week.formatted(.dateTime.month(.defaultDigits).day())) 那週・\(Units.number(unit.displayRounded(value))) \(unit.symbol)"
    }

    private static func weekStarts(count: Int, now: Date) -> [Date] {
        (0..<count).reversed().compactMap { back in
            calendar.date(byAdding: .weekOfYear, value: -back, to: now)
                .flatMap { calendar.dateInterval(of: .weekOfYear, for: $0)?.start }
        }
    }
}

/// 有氧：近 12 週，每週跑步機的分鐘數（強調色的長條，CHANGE_14 §3）。點一下長條（或按住拖曳）浮出「10/19–10/25・120 分鐘」，
/// 選到的那一根維持強調色、其他的變淡，選取消失後恢復
private struct CardioCard: View {
    var minutes: [Double]
    /// 統計快照的「現在」：最後一根是這一週
    var now: Date

    @State private var selected: Date?
    @Binding var expanded: StatsDetail?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            StatsToggle(detail: .cardio, expanded: $expanded) {
                Text("跑步機").font(.headline)
                Spacer()
                Text("本週 \(Units.number(minutes.last ?? 0)) 分鐘")
                    .font(.subheadline.monospacedDigit()).foregroundStyle(Theme.textSecondary)
            }
            if expanded == .cardio {
                let weeks = Self.weekStarts(count: minutes.count, now: now)
                Text("近 12 週・每週跑步機分鐘").font(.caption).foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                let current = selected.flatMap { date in weeks.indices.last { weeks[$0] <= date } }
                Chart {
                    ForEach(Array(zip(weeks, minutes).enumerated()), id: \.offset) { index, entry in
                        BarMark(x: .value("週", entry.0, unit: .weekOfYear, calendar: Self.calendar), y: .value("分鐘", entry.1))
                            .foregroundStyle(ChartEmphasis.series.opacity(
                                ChartEmphasis.barOpacity(index: index, selected: current, count: weeks.count)))
                            .cornerRadius(3)
                    }
                    if let current {
                        RuleMark(x: .value("週", weeks[current], unit: .weekOfYear, calendar: Self.calendar))
                            .foregroundStyle(Theme.textSecondary.opacity(0.25))
                            .annotation(position: .overlay, alignment: .top, spacing: 0,
                                        overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                                PeekLabel(text: label(week: weeks[current], minutes: minutes[current]))
                            }
                    }
                }
                // 上面留空間給標籤
                .chartYScale(domain: 0...((minutes.max() ?? 0) * 1.4))
                .chartXAxis {
                    AxisMarks(values: .stride(by: .weekOfYear, count: 3, calendar: Self.calendar)) { _ in
                        AxisValueLabel(format: .dateTime.month(.defaultDigits).day())
                    }
                }
                .animation(.tap, value: current)
                .chartDateSelection($selected)
                .frame(height: 140)
                .accessibilityIdentifier("cardioChart")
                .accessibilityValue(current.map { label(week: weeks[$0], minutes: minutes[$0]) } ?? "")
            }
        }
        .onChange(of: expanded) { selected = nil }
    }

    /// 週一開始的週（和訓練頻率、今天的日曆一致）
    private static let calendar = TrainingCount.weekCalendar()

    /// 「10/19–10/25・120 分鐘」
    private func label(week: Date, minutes: Double) -> String {
        let last = Self.calendar.date(byAdding: .day, value: 6, to: week) ?? week
        let format = Date.FormatStyle.dateTime.month(.defaultDigits).day()
        return "\(week.formatted(format))–\(last.formatted(format))・\(Units.number(minutes)) 分鐘"
    }

    private static func weekStarts(count: Int, now: Date) -> [Date] {
        (0..<count).reversed().compactMap { back in
            calendar.date(byAdding: .weekOfYear, value: -back, to: now)
                .flatMap { calendar.dateInterval(of: .weekOfYear, for: $0)?.start }
        }
    }
}

/// 訓練頻率（CHANGE_08 §3）：近 12 週或近 12 個月的訓練天數長條（TrainingCount 的規則：以天為單位，同一天的部位合併後疊色），
/// 平均、目標移到圖表上方，與所選的期間一致（CHANGE_23 §5）。
/// 點一下長條顯示那一段的次數和日期範圍（2 秒後消失），按住拖曳時跟著手指；不導向其他頁面
private struct FrequencyCard: View {
    var weeks: TrainingFrequency.Series
    var months: TrainingFrequency.Series
    var goal: Int

    @AppStorage("history.frequencyPeriod") private var period: TrainingFrequency.Period = .week
    @State private var selected: Date?

    var body: some View {
        let series = period == .week ? weeks : months
        let buckets = series.buckets
        let average = series.average
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("訓練頻率").font(.headline)
                Spacer()
                Picker("期間", selection: $period.animation(.tap)) {
                    ForEach(TrainingFrequency.Period.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 138)
                .accessibilityIdentifier("frequencyPeriod")
            }
            let days = buckets.last?.total ?? 0
            let current = Text(period == .week ? "本週 \(days) / \(goal) 天" : "本月 \(days) 天")
                .font(.title3.bold().monospacedDigit())
            let baseline = Text("前 12 \(period == .week ? "週" : "個月")平均 \(Self.format(average)) 天")
                .font(.footnote.monospacedDigit()).foregroundStyle(Theme.textSecondary)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    current
                    Spacer(minLength: 6)
                    baseline
                }
                VStack(alignment: .leading, spacing: 4) {
                    current
                    baseline
                }
            }
            if buckets.allSatisfy({ $0.total == 0 }) {
                Text(period == .week ? "近 12 週沒有訓練紀錄" : "近 12 個月沒有訓練紀錄")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                chart(buckets)
                RegionLegend()
            }
        }
        .card(padding: Metrics.cardPadding)
        .onChange(of: period) { selected = nil }
        #if DEBUG
        // 開發用：-frequencyPeriod month 切到月；-frequencyPeek 3 顯示倒數第 4 段的標籤（截圖用）
        .task {
            if let raw = UserDefaults.standard.string(forKey: "frequencyPeriod"), let value = TrainingFrequency.Period(rawValue: raw) {
                period = value
            }
            if let back = UserDefaults.standard.string(forKey: "frequencyPeek"), let index = Int(back) {
                // 等切換期間清掉選取之後再選
                try? await Task.sleep(for: .milliseconds(300))
                let list = (period == .week ? weeks : months).buckets
                if list.indices.contains(list.count - 1 - index) { selected = list[list.count - 1 - index].start }
            }
        }
        #endif
    }

    private var unit: Calendar.Component { period == .week ? .weekOfYear : .month }
    /// 週一開始的週（和 StatsSnapshot 的分段一致）
    private let calendar = TrainingCount.weekCalendar()

    static func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)))
    }

    private func chart(_ buckets: [TrainingFrequency.Bucket]) -> some View {
        let top = Double(max(buckets.map(\.total).max() ?? 0, 1))
        let selectedIndex = selected.flatMap { date in buckets.firstIndex { $0.start <= date && date < $0.end } }
        let current = selectedIndex.map { buckets[$0] }
        return Chart {
            ForEach(Array(buckets.enumerated()), id: \.element.id) { index, bucket in
                ForEach(DayRegion.stackOrder, id: \.self) { region in
                    if let count = bucket.counts[region], count > 0 {
                        BarMark(x: .value("期間", bucket.start, unit: unit, calendar: calendar), y: .value("天數", count))
                            .foregroundStyle(region.barFill)
                            .opacity(ChartEmphasis.barOpacity(index: index, selected: selectedIndex, count: buckets.count))
                    }
                }
            }
            if let current {
                RuleMark(x: .value("期間", current.start, unit: unit, calendar: calendar))
                    .foregroundStyle(Theme.textSecondary.opacity(0.25))
                    // 放在圖表裡最上面（長條上方留了空間），不蓋到上面的分段切換
                    .annotation(position: .overlay, alignment: .top, spacing: 0,
                                overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        PeekLabel(text: label(current))
                    }
            }
        }
        // 本週或本月還沒有紀錄時也留它的位置（沒有長條的段落不會自己出現在 x 軸上）
        .chartXScale(domain: (buckets.first?.start ?? .now)...(buckets.last?.end ?? .now))
        // 上面留空間給標籤
        .chartYScale(domain: 0...(top * 1.45))
        // 刻度只到最高的長條，上面留給標籤
        .chartYAxis {
            AxisMarks(values: Self.ticks(upTo: top)) { _ in
                AxisGridLine().foregroundStyle(Theme.separator)
                AxisValueLabel().foregroundStyle(Theme.textSecondary)
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: unit, count: 3, calendar: calendar)) { _ in
                AxisValueLabel(format: period == .week ? .dateTime.month(.defaultDigits).day() : .dateTime.month(.defaultDigits))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        // 點一下顯示 2 秒；按住 0.2 秒後拖曳跟著手指，放開後 2 秒消失；上下滑交給捲動
        .chartDateSelection($selected)
        .frame(height: 150)
        // 選取的那一段也給 VoiceOver（UI 測試用它確認點一下有選到）
        .accessibilityIdentifier("frequencyChart")
        .accessibilityValue(current.map(label) ?? "")
    }

    /// 0 到最高值之間的整數刻度（2～4 個）
    static func ticks(upTo top: Double) -> [Double] {
        let step: Double = top <= 4 ? 1 : top <= 10 ? 2 : top <= 25 ? 5 : top <= 50 ? 10 : 20
        return Array(stride(from: 0, through: top, by: step))
    }

    /// 「10/13–10/19・3 天」或「2026 年 9 月・12 天」
    private func label(_ bucket: TrainingFrequency.Bucket) -> String {
        if period == .month {
            let parts = calendar.dateComponents([.year, .month], from: bucket.start)
            return "\(parts.year ?? 0) 年 \(parts.month ?? 0) 月・\(bucket.total) 天"
        }
        let last = calendar.date(byAdding: .day, value: -1, to: bucket.end) ?? bucket.end
        let format = Date.FormatStyle.dateTime.month(.defaultDigits).day()
        return "\(bucket.start.formatted(format))–\(last.formatted(format))・\(bucket.total) 天"
    }
}

/// 先比較推拉組數，展開才看單邊、爆發和逐類明細。
private struct BalanceCard: View {
    var balance: StatsSnapshot.Balance
    var content: BalanceCardContent
    @Binding var expanded: StatsDetail?

    var body: some View {
        if case .rows(let rows) = content {
            VStack(alignment: .leading, spacing: 10) {
                StatsToggle(detail: .balance, expanded: $expanded) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("平衡・近 30 天").font(.headline)
                        HStack {
                            Text("推 \(balance.push) 組・拉 \(balance.pull) 組").monospacedDigit()
                            if pullIsLow { Text.warning("拉偏少") }
                        }
                        .font(.subheadline)
                    }
                    Spacer(minLength: 0)
                }
                if expanded == .balance {
                    Text("單邊 \(balance.unilateralSessions) 次・爆發 \(balance.explosiveSessions) 次")
                        .font(.subheadline.monospacedDigit()).foregroundStyle(Theme.textSecondary)
                    categories(rows)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("balanceCard")
        }
    }

    /// 9 個分類的組數長條；0 組寫「0 沒練」
    @ViewBuilder
    private func categories(_ rows: [BalanceCardContent.Row]) -> some View {
        let maxCount = max(rows.map(\.count).max() ?? 0, 1)
        Divider().overlay(Theme.separator).padding(.vertical, 4)
        HStack(alignment: .firstTextBaseline) {
            Text("各分類").font(.caption).foregroundStyle(Theme.textSecondary)
            Spacer()
            Text("組數").font(.caption).foregroundStyle(Theme.textSecondary)
        }
        ForEach(rows) { row in
            HStack(spacing: 10) {
                Text(row.category.title)
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 84, alignment: .leading)
                ThinBar(fraction: Double(row.count) / Double(maxCount), color: Theme.textSecondary)
                    .opacity(row.count == 0 ? 0 : 1)
                Text(row.text)
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(row.isNeglected ? Theme.warning : Theme.textPrimary)
                    .lineLimit(1)
                    .frame(width: 64, alignment: .trailing)
            }
            .frame(minHeight: 24)
        }
    }

    private var pullIsLow: Bool { balance.pull < balance.push }
}
