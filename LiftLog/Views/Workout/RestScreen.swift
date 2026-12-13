import SwiftUI

/// 休息畫面（CHANGE_20 §4，照設計提案）：大的倒數環、「休息」和剩下的時間、
/// −15／+15／跳過三個實體按鈕，和「下一組」卡片（和即時動態的「下一組」同一份內容）。
/// CHANGE_21 §4 起休息中每次打開訓練畫面都先顯示它。「看訓練內容」或點「下一組」卡片切到訓練內容、面板停在下一組
/// （倒數照舊在最上面，點它回到這裡）；跳過或倒數結束時自己收起。
/// 倒數的數字是系統的計時文字；環每半秒畫一次（不是一直跑的動畫）
struct RestScreen: View {
    let session: WorkoutSession
    var onBack: () -> Void

    @Environment(RestTimer.self) private var timer
    @AppStorage(WeightUnit.storageKey) private var unit: WeightUnit = .kg

    var body: some View {
        if let start = timer.startDate, let end = timer.endDate {
            let next = WorkoutActivityAttributes.ContentState.make(session: session, rest: nil, unit: unit)
            ScrollView {
                VStack(spacing: 28) {
                    ring(start: start, end: end)
                        .padding(.top, 24)
                    HStack(spacing: 10) {
                        key("−15", label: "減 15 秒", prominent: false) { timer.adjust(by: -15) }
                        key("+15", label: "加 15 秒", prominent: false) { timer.adjust(by: 15) }
                        key("跳過", label: "跳過休息", prominent: true) { timer.skip() }
                    }
                    if next.setNumber > 0 {
                        // 整張卡片都能點（按壓時換成按壓色）：切到訓練內容，面板停在這一組
                        Button(action: onBack) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("下一組").font(.footnote).foregroundStyle(Theme.textSecondary)
                                HStack(alignment: .firstTextBaseline) {
                                    Text(next.exerciseName ?? "").font(.title3.weight(.heavy)).lineLimit(1)
                                    Spacer(minLength: 8)
                                    Text(next.setText).font(.subheadline).foregroundStyle(Theme.textSecondary)
                                }
                                if let value = next.value {
                                    Text(value).font(.system(size: 30, weight: .heavy, design: .rounded)).monospacedDigit()
                                }
                            }
                            .foregroundStyle(Theme.textPrimary)
                            .padding(18)
                        }
                        .buttonStyle(.tapCard)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("restNextSet")
                    }
                    Button("看訓練內容", action: onBack)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .buttonStyle(.pressable)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("restBack")
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Theme.background)
            .accessibilityIdentifier("restScreen")
        }
    }

    /// 大的倒數環：主要文字色的進度（休息倒數是中性的，CHANGE_13 §3），中間「休息」、剩下的時間、共多久
    private func ring(start: Date, end: Date) -> some View {
        let total = max(end.timeIntervalSince(start), 1)
        return ZStack {
            Circle().stroke(Theme.field, lineWidth: 12)
            TimelineView(.periodic(from: start, by: 0.5)) { context in
                let left = min(max(end.timeIntervalSince(context.date), 0), total)
                Circle()
                    .trim(from: 0, to: left / total)
                    .stroke(Theme.textPrimary, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 2) {
                Text("休息").font(.subheadline.weight(.bold)).foregroundStyle(Theme.textSecondary).tracking(4)
                Text(timerInterval: start...end, countsDown: true)
                    .font(.system(size: 64, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("restScreenCountdown")
                Text("共 \(WorkoutSession.format(duration: total))").font(.footnote).foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(width: 260, height: 260)
    }

    private func key(_ title: String, label: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline.monospacedDigit())
                .fontDesign(.rounded)
                .foregroundStyle(prominent ? Theme.onAccent : Theme.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(prominent ? Theme.accent : Theme.field, in: .rect(cornerRadius: Metrics.buttonRadius, style: .continuous))
        }
        .buttonStyle(.tactile(prominent: prominent))
        .accessibilityLabel(label)
    }
}
