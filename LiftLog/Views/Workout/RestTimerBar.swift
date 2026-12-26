import SwiftUI

/// 訓練中畫面頂部的休息倒數：-15 秒、+15 秒、跳過。
/// 倒數和進度條是系統的計時文字和計時進度條，自己跳秒（CHANGE_12 §1）；調整或跳過時換掉時間區間，畫面立刻更新。
/// 和休息畫面是同一個 RestTimer，兩邊的 −15、+15、跳過立刻同步。點三顆按鈕以外的地方回到休息畫面（CHANGE_21 §4）
struct RestTimerBar: View {
    var onTap: () -> Void = {}

    @Environment(RestTimer.self) private var timer

    var body: some View {
        if let start = timer.startDate, let end = timer.endDate {
            let interval = start...end
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: "timer").foregroundStyle(Theme.textSecondary)
                    Text("休息 \(Text(timerInterval: interval, countsDown: true))")
                        .font(.title3.bold().monospacedDigit())
                        .accessibilityIdentifier("restCountdown")
                    Spacer()
                    step("-15") { timer.adjust(by: -15) }
                    step("+15") { timer.adjust(by: 15) }
                    step("跳過") { timer.skip() }
                }
                ProgressView(timerInterval: interval, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(Theme.textPrimary)
            }
            // 膠囊按鈕的半徑 18 ＋ 內距 14 = 卡片的圓角 32（CHANGE_24 §1）
            .padding(14)
            .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).stroke(Theme.separator))
            // 按鈕自己接手點擊；其他地方（倒數、進度條、空白）回到休息畫面
            .contentShape(.rect(cornerRadius: Theme.cardRadius))
            .onTapGesture(perform: onTap)
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: "回到休息畫面", onTap)
            .accessibilityIdentifier("restBar")
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private func step(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(Theme.field, in: .capsule)
            .buttonStyle(.pressable)
    }
}

/// 頂部的計時器按鈕：沒在倒數時可以手動開始
struct RestTimerMenu: View {
    @Environment(RestTimer.self) private var timer
    var defaultSeconds: Int

    var body: some View {
        Menu {
            Button("開始休息 \(defaultSeconds) 秒") { timer.start(seconds: defaultSeconds) }
            ForEach([60, 90, 120, 180, 240].filter { $0 != defaultSeconds }, id: \.self) { seconds in
                Button("\(seconds) 秒") { timer.start(seconds: seconds) }
            }
            if timer.isRunning {
                Button("跳過休息", systemImage: "forward.end", role: .destructive) { timer.skip() }
            }
        } label: {
            Image(systemName: timer.isRunning ? "timer.circle.fill" : "timer")
                .foregroundStyle(timer.isRunning ? Theme.accent : Theme.textPrimary)
        }
    }
}
