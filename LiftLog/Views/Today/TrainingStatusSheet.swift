import SwiftUI
import SwiftData
import UIKit

/// 「訓練狀態」浮窗（CHANGE_10 §3）：點今天的日曆卡打開。高度等於內容的高度（CHANGE_11 §7，拿掉半高）：
/// 量捲動內容的高度加上標題列，打開就看得到全部；超過螢幕（例如系統字級很大）時用全高，內容可以捲動。
/// 本週三行與完整日曆；輪替狀態四列（ME 下肢、ME 上肢、DE 下肢、DE 上肢）。數字都從 StatsCache 讀（TrainingStatus）
struct TrainingStatusSheet: View {
    @Environment(StatsCache.self) private var stats
    /// 每週目標：設定過就用設定的，沒設定過用近 12 週的平均（CHANGE_09 §1）
    @AppStorage(WeeklyGoal.goalKey) private var storedGoal = 0
    /// 內容需要的高度（量到之前用半高）
    @State private var contentHeight: CGFloat?

    var body: some View {
        let status = stats.snapshot.trainingStatus
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    weekCard(status)
                    rotationCard(status)
                }
                .padding(16)
            }
            // 捲動內容＋上面的 inset（標題列）就是浮窗需要的高度；底部的安全區域（Home 指示條）系統的高度另外加
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                (geometry.contentSize.height + geometry.contentInsets.top).rounded(.up)
            } action: { _, height in
                contentHeight = height
            }
            .screenBackground()
            .navigationTitle("訓練狀態")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([detent])
        .presentationDragIndicator(.visible)
    }

    /// 內容的高度；比螢幕高時用全高（內容捲動）
    private var detent: PresentationDetent {
        guard let contentHeight else { return .medium }
        return contentHeight >= Self.screenHeight ? .large : .height(contentHeight)
    }

    private static var screenHeight: CGFloat {
        (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen.bounds.height ?? 800
    }

    private func weekCard(_ status: TrainingStatus) -> some View {
        let goal = WeeklyGoal.goal(stored: storedGoal, automatic: stats.snapshot.automaticWeeklyGoal)
        let week = status.thisWeek, last = status.lastWeek
        return VStack(alignment: .leading, spacing: 6) {
            Text("本週・\(week.days) 天（目標 \(goal)）・\(week.sets) 組")
                .font(.headline.monospacedDigit())
            // 下肢、上肢前面是部位色的圓點，和「本週」卡的圓點同一組顏色（CHANGE_13 §3）
            Text("\(dot(Theme.lowerBody))下肢 \(week.lower)・\(dot(Theme.upperBody))上肢 \(week.upper)・其他 \(week.other) 組・有氧 \(Units.number(week.cardioMinutes)) 分鐘")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
            Text("上週同期：\(last.days) 天・\(last.sets) 組")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
            if !stats.snapshot.dayRegions.isEmpty {
                Divider().overlay(Theme.separator).padding(.vertical, 4)
                WeekCalendar(regions: stats.snapshot.dayRegions, now: stats.snapshot.now)
                RegionLegend(style: .cells)
            }
        }
        .card(padding: Metrics.cardPadding)
    }

    private func dot(_ color: Color) -> Text {
        Text("\(Image(systemName: "circle.fill")) ").font(.caption2).foregroundStyle(color)
    }

    private func rotationCard(_ status: TrainingStatus) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("輪替狀態").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                .padding(.bottom, 4)
            // 只顯示資訊，不能點、沒有按壓回饋（CHANGE_14 §4；以前打開那次訓練的摘要浮窗）
            ForEach(Array(status.rotation.enumerated()), id: \.element.id) { index, row in
                if index > 0 { Divider().overlay(Theme.separator) }
                rotationRow(row)
            }
        }
        .card(padding: Metrics.cardPadding)
    }

    private func rotationRow(_ row: TrainingStatus.Rotation) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(row.dayType.title).font(.headline)
                if row.isNext { AccentChip(text: "下一次") }
                Spacer(minLength: 8)
                lastText(row)
            }
            Text(mainText(row))
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .padding(.vertical, 6)
    }

    /// 「12 天前（10/15）」；超過 14 天用 warning 色加圖示（CHANGE_14 §2）；沒有紀錄「還沒練過」
    @ViewBuilder
    private func lastText(_ row: TrainingStatus.Rotation) -> some View {
        if let date = row.lastDate {
            let days = TrainingStatus.daysAgo(date, now: stats.snapshot.now, calendar: .current)
            Text.warning("\(days) 天前（\(date.formatted(.dateTime.month(.defaultDigits).day()))）",
                         when: TrainingStatus.isStale(daysAgo: days))
                .font(.subheadline.monospacedDigit())
        } else {
            Text("還沒練過").font(.subheadline).foregroundStyle(Theme.textSecondary)
        }
    }

    /// 「主項：上次 深蹲 → 下次 傳統硬舉」；沒有上次「主項：下次 深蹲」
    private func mainText(_ row: TrainingStatus.Rotation) -> String {
        let next = row.nextMain.map { "下次 \($0)" } ?? "下次 —"
        guard let last = row.lastMain else { return "主項：\(next)" }
        return "主項：上次 \(last) → \(next)"
    }

}
