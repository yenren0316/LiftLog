import SwiftUI

/// 「目前這組」（CHANGE_19 §3）：進行中的訓練裡，目前這組（第一個沒打勾的組，和即時動態的「下一組」同一個）
/// 所在的動作卡片上方。大字的重量、重量轉盤（兩旁 −、＋）、次數的 −、＋，和實體按鈕「完成第 N 組」。
/// 轉盤和次數改的是那一組的值（和在表格裡輸入一樣）；完成和表格的 ✓ 同一個函式（WorkoutService.complete）
struct CurrentSetPanel: View {
    /// 組號（「3」「W」「M」）
    var number: String
    /// 這一組的重量和次數：已填的值，沒填時是灰字預填（isPlaceholder）
    var weightKg: Double?
    var weightIsPlaceholder: Bool
    var reps: Int?
    var repsIsPlaceholder: Bool
    var unit: WeightUnit
    /// 每一格（目前的單位，RoundingSteps）
    var step: Double
    var allowsNegative: Bool
    var isAssisted: Bool
    var unilateral: Bool
    var canComplete: Bool
    var setWeightKg: (Double) -> Void
    var setReps: (Int) -> Void
    var complete: () -> Void

    private var displayValue: Double? { weightKg.map { unit.displayRounded(unit.fromKg($0)) } }

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("目前這組").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                Spacer()
                Text("第 \(number) 組").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(weightKg.map { unit.format(kg: $0) } ?? "—")
                    .font(.system(size: 60, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(weightIsPlaceholder ? Theme.textSecondary : Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText(value: displayValue ?? 0))
                Text(isAssisted ? "輔助 \(unit.symbol)" : unit.symbol)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.textSecondary)
            }
            .accessibilityHidden(true)
            HStack(spacing: 8) {
                stepButton("minus", label: "減 \(Units.number(step)) \(unit.symbol)") { move(by: -1) }
                WeightDialView(value: displayValue ?? 0, step: step, range: WeightDial.range(allowsNegative: allowsNegative),
                               unit: unit) { setWeightKg(unit.toKg($0)) }
                stepButton("plus", label: "加 \(Units.number(step)) \(unit.symbol)") { move(by: 1) }
            }
            HStack {
                Text(unilateral ? "次／邊" : "次數").font(.headline)
                Spacer()
                stepButton("minus", label: "少一下") { setReps(WeightDial.reps(reps, by: -1)) }
                Text(reps.map(String.init) ?? "—")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(repsIsPlaceholder ? Theme.textSecondary : Theme.textPrimary)
                    .frame(minWidth: 52)
                    .contentTransition(.numericText(value: Double(reps ?? 0)))
                    .accessibilityElement()
                    .accessibilityLabel("次數")
                    .accessibilityValue(reps.map { "\($0) 下" } ?? "沒有")
                    .accessibilityAdjustableAction { direction in
                        setReps(WeightDial.reps(reps, by: direction == .increment ? 1 : -1))
                    }
                stepButton("plus", label: "多一下") { setReps(WeightDial.reps(reps, by: 1)) }
            }
            PrimaryButton(title: completeTitle, isEnabled: canComplete, action: complete)
                .accessibilityIdentifier("completeCurrentSet")
        }
        .padding(14)
        .background(Theme.field.opacity(0.55), in: .rect(cornerRadius: 22, style: .continuous))
        .sensoryFeedback(.selection, trigger: reps)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("currentSetPanel")
    }

    /// 「完成第 3 組・50 kg × 5」
    private var completeTitle: String {
        var parts = ["完成第 \(number) 組"]
        if let weightKg, let reps { parts.append("\(unit.formatWithUnit(kg: weightKg)) × \(reps)") }
        return parts.joined(separator: "・")
    }

    private func move(by steps: Int) {
        let start = displayValue ?? 0
        setWeightKg(unit.toKg(WeightDial.value(start: start, steps: steps, step: step,
                                               range: WeightDial.range(allowsNegative: allowsNegative))))
    }

    private func stepButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.bold))
                .frame(width: 46, height: 52)
                .background(Theme.field, in: .rect(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(label)
    }
}

/// 重量轉盤：左右拖曳，刻度跟著手指走，每過一格換一個值（selection 觸覺）；放開後刻度回到格子上。
/// 中間是強調色的指針。VoiceOver 是可調整的控制（上下滑一次一格）
struct WeightDialView: View {
    /// 目前的單位
    var value: Double
    var step: Double
    var range: ClosedRange<Double>
    var unit: WeightUnit
    var onChange: (Double) -> Void

    @State private var dragStart: Double?
    @State private var residual: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let mid = geo.size.width / 2
            let count = Int(mid / WeightDial.spacing) + 2
            ZStack(alignment: .topLeading) {
                ForEach(WeightDial.ticks(around: value, step: step, count: count, range: range), id: \.offset) { tick in
                    let x = mid + CGFloat(tick.offset) * WeightDial.spacing
                    Capsule()
                        .fill(tick.isMajor ? Theme.textPrimary : Theme.textSecondary.opacity(0.6))
                        .frame(width: 2, height: tick.isMajor ? 24 : 12)
                        .position(x: x, y: geo.size.height - 8 - (tick.isMajor ? 12 : 6))
                    if tick.isMajor {
                        Text(Units.number(tick.value))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize()
                            .position(x: x, y: 11)
                    }
                }
            }
            .offset(x: residual)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipped()
            .overlay {
                Capsule().fill(Theme.accent).frame(width: 3).padding(.vertical, 5)
            }
        }
        .frame(height: 52)
        .background(Theme.background, in: .rect(cornerRadius: 14, style: .continuous))
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { drag in
                    if dragStart == nil {
                        dragStart = value
                        dismissKeyboard()
                    }
                    let steps = WeightDial.steps(translation: drag.translation.width)
                    residual = drag.translation.width + CGFloat(steps) * WeightDial.spacing
                    guard let start = dragStart else { return }
                    let next = WeightDial.value(start: start, steps: steps, step: step, range: range)
                    if steps != 0, next != value { onChange(next) }
                }
                .onEnded { _ in
                    dragStart = nil
                    withAnimation(.snappy(duration: 0.2)) { residual = 0 }
                }
        )
        .sensoryFeedback(.selection, trigger: value)
        .accessibilityElement()
        .accessibilityLabel("重量轉盤")
        .accessibilityValue("\(Units.number(value)) \(unit == .kg ? "公斤" : "磅")")
        .accessibilityAdjustableAction { direction in
            onChange(WeightDial.value(start: value, steps: direction == .increment ? 1 : -1, step: step, range: range))
        }
        .accessibilityIdentifier("weightDial")
    }
}
