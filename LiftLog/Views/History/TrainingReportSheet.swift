import SwiftUI
import SwiftData
import UIKit

/// 訓練報告（CHANGE_25）：選區間、看卡片、分享 Markdown 檔（或複製全文）。從歷程右上角的 ⋯ 打開。
/// 卡片和 Markdown 都是同一份 TrainingReport；讀資料、計算、寫檔都在背景，換區間時畫面不會頓。
/// 只列事實：沒有評語、沒有建議，也不用顏色表示好壞
struct TrainingReportSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(StatsCache.self) private var stats
    @AppStorage(ReportRange.storageKey) private var range: ReportRange = .fourWeeks
    @AppStorage(ReportRange.customKey) private var customDays = ""
    @AppStorage(WeightUnit.storageKey) private var unit: WeightUnit = .kg
    @AppStorage(WeeklyGoal.goalKey) private var storedGoal = 0
    @AppStorage(WeeklyGoal.cardioOnlyCountsKey) private var cardioOnlyCounts = false

    /// 報告的條件；改變時重算。version 是統計快照的時間：存檔或換日之後紀錄可能變了，要重讀
    private struct Request: Hashable {
        var version: Date
        var period: ReportPeriod
        var settings: TrainingReport.Settings
    }

    private struct Prepared {
        var request: Request
        var report: TrainingReport
        var markdown: TrainingReport.Markdown
    }

    /// 檔案的內容：哪一份報告、輸入的文字
    private struct FileRequest: Hashable {
        var report: Request?
        var message: String
    }

    private let calendar = ReportDate.calendar()
    /// 讀一次，換區間時共用
    @State private var loader: (version: Date, task: Task<TrainingReport.Source, any Error>)?
    @State private var prepared: Prepared?
    @State private var loadFailed = false
    /// 「想跟 Claude 說的」：只在這個 sheet 開著時保留，不存
    @State private var message = ""
    @State private var file: (request: FileRequest, url: URL)?
    @State private var fileFailed = false
    /// 複製了幾次（觸覺和「已複製」）
    @State private var copies = 0
    @State private var showsCopied = false

    /// 今天：和其他畫面的「N 天前」同一個時間點，跨過午夜會跟著換
    private var today: Date { stats.snapshot.now }

    private var period: ReportPeriod { range.period(custom: customDays, now: today, calendar: calendar) }

    private var request: Request {
        let goal = WeeklyGoal.goal(stored: storedGoal, automatic: stats.snapshot.automaticWeeklyGoal)
        return Request(version: today, period: period,
                       settings: .init(unit: unit, weeklyGoal: goal, cardioOnlyCounts: cardioOnlyCounts))
    }

    private var fileRequest: FileRequest { FileRequest(report: prepared?.request, message: message) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    rangeCard
                    reportCard
                    shareCard
                }
                .padding(16)
            }
            .screenBackground()
            .navigationTitle("訓練報告")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // 左上角是系統的關閉按鈕，也可以往下拖關閉
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                        .accessibilityIdentifier("closeReport")
                }
            }
        }
        #if DEBUG
        // 開發用：-reportRange 2｜4｜8 指定區間，-reportRange 2026-11-30,2026-12-27 指定自訂日期（搭配 -openReport YES）
        .onAppear {
            guard let raw = UserDefaults.standard.string(forKey: "reportRange") else { return }
            if let preset = ReportRange.allCases.first(where: { $0.weeks.map(String.init) == raw }) {
                range = preset
            } else {
                customDays = raw
                range = .custom
            }
        }
        #endif
        .task(id: request) { await update(request) }
        .task(id: fileRequest) { await writeFile(fileRequest) }
        .task(id: copies) {
            guard copies > 0 else { return }
            showsCopied = true
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { showsCopied = false }
        }
        .sensoryFeedback(.success, trigger: copies)
    }

    // MARK: 區間

    private var rangeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("區間", selection: $range.animation(.tap)) {
                ForEach(ReportRange.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("reportRange")
            if range == .custom {
                dateRow("開始日") {
                    DatePicker("開始日", selection: firstDay, in: ...today, displayedComponents: .date)
                        .accessibilityIdentifier("reportFirstDay")
                }
                dateRow("結束日") {
                    // 不早於開始日、不晚於今天
                    DatePicker("結束日", selection: lastDay, in: period.start...max(period.start, today), displayedComponents: .date)
                        .accessibilityIdentifier("reportLastDay")
                }
            }
        }
        .card(padding: Metrics.cardPadding)
    }

    private func dateRow(_ title: String, @ViewBuilder picker: () -> some View) -> some View {
        HStack {
            Text(title).foregroundStyle(Theme.textSecondary)
            Spacer()
            picker().labelsHidden()
        }
    }

    /// 開始日改到結束日之後時，結束日跟著移到同一天
    private var firstDay: Binding<Date> {
        Binding { period.start } set: { setCustom(from: $0, through: max($0, period.lastDay)) }
    }

    private var lastDay: Binding<Date> {
        Binding { period.lastDay } set: { setCustom(from: period.start, through: $0) }
    }

    private func setCustom(from first: Date, through last: Date) {
        customDays = ReportDate.iso(first, calendar: calendar) + "," + ReportDate.iso(last, calendar: calendar)
    }

    // MARK: 卡片

    private var reportCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let report = prepared?.report {
                ReportCardContent(report: report)
            } else if !loadFailed {
                ProgressView().frame(maxWidth: .infinity, minHeight: 160)
            }
            if loadFailed {
                Text.warning("讀不到訓練紀錄，關掉再打開試試").font(.subheadline)
            }
        }
        .card(padding: Metrics.cardPadding)
    }

    // MARK: 想說的、分享、複製

    /// 有報告而且區間裡有訓練
    private var canShare: Bool { prepared.map { !$0.report.isEmpty } ?? false }

    private var shareCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("想跟 Claude 說的").font(.headline)
            TextField("想跟 Claude 說的", text: $message,
                      prompt: Text("最近的狀態、不舒服的地方、想問的事").foregroundStyle(Theme.textSecondary), axis: .vertical)
                .lineLimit(3...10)
                .padding(12)
                .background(Theme.field, in: .rect(cornerRadius: Metrics.buttonRadius, style: .continuous))
                .accessibilityIdentifier("reportMessage")
            shareButton
            PrimaryButton(title: showsCopied ? "已複製" : "複製全文", systemImage: showsCopied ? "checkmark" : "doc.on.doc",
                          prominent: false, isEnabled: canShare, action: copy)
                .accessibilityIdentifier("copyReport")
            if fileFailed && canShare {
                Text.warning("準備報告檔失敗，可以改用「複製全文」").font(.footnote)
            }
        }
        .card(padding: Metrics.cardPadding)
    }

    /// 系統分享實體的 .md 檔（和「匯出 JSON」同一種做法）。檔案在背景重寫的那一瞬間（剛打字、剛換區間）先不接受點擊，
    /// 分享出去的一定是畫面上的內容
    @ViewBuilder
    private var shareButton: some View {
        if canShare, let file {
            ShareLink(item: file.url) {
                PrimaryButtonLabel(title: "分享報告", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.tactile)
            .allowsHitTesting(file.request == fileRequest && prepared?.request == request)
            .accessibilityIdentifier("shareReport")
        } else {
            PrimaryButton(title: "分享報告", systemImage: "square.and.arrow.up", isEnabled: false) {}
                .accessibilityIdentifier("shareReport")
        }
    }

    private func copy() {
        guard let prepared else { return }
        UIPasteboard.general.string = prepared.markdown.text(message: message)
        copies += 1
    }

    // MARK: 背景工作

    private func update(_ request: Request) async {
        do {
            let source = try await source(version: request.version)
            guard !Task.isCancelled else { return }
            let (report, markdown) = await TrainingReport.prepare(source, period: request.period, settings: request.settings,
                                                                  now: AppClock.now, calendar: calendar)
            guard !Task.isCancelled else { return }
            prepared = Prepared(request: request, report: report, markdown: markdown)
            loadFailed = false
        } catch {
            loader = nil
            prepared = nil
            loadFailed = true
        }
    }

    /// 全部的紀錄。讀取不跟著畫面的 task 取消：讀到一半換區間時，新的區間接著用同一次讀取
    private func source(version: Date) async throws -> TrainingReport.Source {
        if let loader, loader.version == version { return try await loader.task.value }
        let container = context.container
        let isFirst = loader == nil
        let task = Task {
            if isFirst { await TrainingReportFile.shared.removeAll() }
            return try await TrainingReport.Source.load(from: container)
        }
        loader = (version, task)
        return try await task.value
    }

    private func writeFile(_ request: FileRequest) async {
        guard let prepared, !prepared.report.isEmpty else { return }
        do {
            let url = try await TrainingReportFile.shared.write(prepared.markdown, message: request.message)
            guard !Task.isCancelled else { return }
            file = (request, url)
            fileFailed = false
            #if DEBUG
            // 開發用：-dumpReport <路徑> 把報告的 Markdown 另外寫一份（產生 tools/screens/change25/sample_report.md）
            if let path = UserDefaults.standard.string(forKey: "dumpReport") {
                try prepared.markdown.text(message: request.message).write(to: URL(filePath: path), atomically: true, encoding: .utf8)
            }
            #endif
        } catch is CancellationError {
            // 已經有更新的內容，由新的 task 寫
        } catch {
            file = nil
            fileFailed = true
        }
    }
}

/// 報告卡片的內容（CHANGE_25 §2）：日期範圍、訓練天數和目標、體重變化、主項估算 1RM、四種日型各幾次。
/// 只有一眼要看到的摘要，完整的內容在 Markdown。字變大時改成上下排，不截斷
private struct ReportCardContent: View {
    var report: TrainingReport

    private var unit: WeightUnit { report.settings.unit }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(report.period.start.shortDate(in: report.calendar))～\(report.period.lastDay.shortDate(in: report.calendar))")
                .font(.headline.monospacedDigit())
                .accessibilityIdentifier("reportPeriod")
            Text("\(report.period.days) 天").font(.subheadline.monospacedDigit()).foregroundStyle(Theme.textSecondary)
        }
        if report.isEmpty {
            divider
            Text("這段時間沒有訓練")
                .foregroundStyle(Theme.textSecondary)
                .accessibilityIdentifier("reportEmpty")
        } else {
            divider
            row("訓練天數", "\(report.current.trainingDays) 天", detail: "目標 \(report.targetDays) 天")
            if let delta = report.bodyWeightDelta {
                row("體重變化", "\(delta) \(unit.symbol)")
            }
            let lifts = report.maxEffortLifts
            if !lifts.isEmpty {
                divider
                heading("主項估算 1RM（\(unit.symbol)）", detail: "區間前 → 區間內")
                ForEach(lifts) { lift in
                    row(lift.name, "\(estimate(lift.before)) → \(estimate(lift.within))")
                }
            }
            divider
            heading("日型次數")
            ForEach(DayType.allCases) { dayType in
                row(dayType.title, "\(report.dayTypes[dayType] ?? 0) 次")
            }
            if report.otherSessions > 0 {
                row("其他", "\(report.otherSessions) 次")
            }
        }
    }

    private var divider: some View { Divider().overlay(Theme.separator) }

    private func estimate(_ value: TrainingReport.Estimate?) -> String {
        value.map { report.weight($0.kg) } ?? "—"
    }

    private func heading(_ title: String, detail: String? = nil) -> some View {
        fitting(Text(title).fontWeight(.semibold), detail.map { Text($0) })
            .font(.subheadline)
            .foregroundStyle(Theme.textSecondary)
    }

    private func row(_ title: String, _ value: String, detail: String? = nil) -> some View {
        fitting(Text(title), HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(value).font(.headline.monospacedDigit())
            if let detail { Text(detail).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.textSecondary) }
        })
        .accessibilityElement(children: .combine)
    }

    /// 左右放得下就同一列，放不下時（長的動作名稱、系統字級很大）改成上下兩列
    private func fitting(_ leading: some View, _ trailing: some View) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                leading.lineLimit(1)
                Spacer(minLength: 0)
                trailing.lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 2) {
                leading
                trailing
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private extension Date {
    /// 「2026/12/27」，用報告的日曆（西元）
    func shortDate(in calendar: Calendar) -> String {
        ReportDate.iso(self, calendar: calendar).replacingOccurrences(of: "-", with: "/")
    }
}
