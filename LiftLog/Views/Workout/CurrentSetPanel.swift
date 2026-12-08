import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// 「目前這組」（CHANGE_19 §3）：進行中的訓練裡，目前這組（第一個沒打勾的組，和即時動態的「下一組」同一個）
/// 所在的動作卡片上方。大字的重量、重量轉盤（兩旁 −、＋）、次數的 −、＋，和實體按鈕「完成第 N 組」。
/// CHANGE_20 §3 加上這個動作每一組的進度圓點（「目前這組」那一列的右邊）、「上一次」（重量的右邊），
/// 和最下面的「接下來」（下一個動作）。
/// 轉盤和次數改的是那一組的值（和在表格裡輸入一樣）；完成和表格的 ✓ 同一個函式（WorkoutService.complete）
struct CurrentSetPanel: View {
    /// 進度圓點的一顆：組號和狀態
    struct Dot: Identifiable {
        enum State { case done, current, upcoming }
        var id: UUID
        var label: String
        var state: State
    }

    /// 接下來的動作：名稱、「3 組・上次 45 kg」
    struct UpNext {
        var name: String
        var detail: String
        var open: () -> Void
    }

    /// 組號（「3」「W」「M」）
    var number: String
    /// 這個動作每一組（依順序）
    var dots: [Dot] = []
    /// 上一次「55 × 8」（來自其他角色時「・ME」）；沒有時 nil
    var previous: String?
    var upNext: UpNext?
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
            header
            HStack(alignment: .lastTextBaseline, spacing: 6) {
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
                Spacer(minLength: 8)
                if let previous {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("上一次").font(.caption)
                        Text(previous).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1)
                    }
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("上一次 \(previous)")
                    .accessibilityIdentifier("previousSet")
                }
            }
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
            if let upNext {
                Button(action: upNext.open) {
                    HStack(spacing: 10) {
                        Text("接下來").font(.footnote).foregroundStyle(Theme.textSecondary)
                        Text(upNext.name).font(.subheadline.weight(.bold)).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(upNext.detail).font(.footnote).foregroundStyle(Theme.textSecondary).lineLimit(1)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(Theme.background.opacity(0.6), in: .rect(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.pressable)
                .accessibilityIdentifier("upNext")
            }
        }
        .padding(14)
        .background(Theme.field.opacity(0.55), in: .rect(cornerRadius: 22, style: .continuous))
        .sensoryFeedback(.selection, trigger: reps)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("currentSetPanel")
    }

    /// 「目前這組」和這個動作每一組的進度圓點（CHANGE_20 §3）：圓點在同一列的右邊，放不下時換到下一行；
    /// 只有一組時寫「第 1 組」
    @ViewBuilder private var header: some View {
        let title = Text("目前這組").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSecondary)
        if dots.count > 1 {
            ViewThatFits(in: .horizontal) {
                HStack {
                    title
                    Spacer(minLength: 8)
                    SetDots(dots: dots, wraps: false)
                }
                VStack(alignment: .leading, spacing: 8) {
                    title
                    SetDots(dots: dots, wraps: true)
                }
            }
        } else {
            HStack(alignment: .firstTextBaseline) {
                title
                Spacer()
                Text("第 \(number) 組").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            }
        }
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

/// 這個動作每一組的進度圓點（CHANGE_20 §3）：完成的是 done 色加勾勾，目前這組強調色的外框，之後的中性色；
/// 每顆寫組號（熱身 W、MAX M），不只靠顏色
private struct SetDots: View {
    var dots: [CurrentSetPanel.Dot]
    /// 放不下一列時換行（在「目前這組」下面）
    var wraps: Bool

    private static let size: CGFloat = 26

    var body: some View {
        Group {
            if wraps {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: Self.size, maximum: Self.size + 8), spacing: 5)], alignment: .leading,
                          spacing: 5) { cells }
            } else {
                HStack(spacing: 5) { cells }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("setDots")
    }

    private var cells: some View {
        ForEach(dots) { dot in
            ZStack {
                switch dot.state {
                case .done:
                    Circle().fill(Theme.done)
                    Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(Theme.background)
                case .current:
                    Circle().fill(Theme.background)
                    Circle().strokeBorder(Theme.accent, lineWidth: 2.5)
                    Text(dot.label).font(.footnote.weight(.heavy)).fontDesign(.rounded)
                case .upcoming:
                    Circle().fill(Theme.field)
                    Text(dot.label).font(.footnote.weight(.bold)).fontDesign(.rounded).foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(width: Self.size, height: Self.size)
            .accessibilityElement()
            .accessibilityLabel("第 \(dot.label) 組")
            .accessibilityValue(dot.state == .done ? "已完成" : dot.state == .current ? "目前這組" : "還沒做")
        }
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
        // 只認左右的拖曳（CHANGE_20 §3）：上下的拖曳交給清單捲動
        .gesture(
            HorizontalDragGesture { translation in
                if dragStart == nil {
                    dragStart = value
                    dismissKeyboard()
                }
                let steps = WeightDial.steps(translation: translation)
                residual = translation + CGFloat(steps) * WeightDial.spacing
                guard let start = dragStart else { return }
                let next = WeightDial.value(start: start, steps: steps, step: step, range: range)
                if steps != 0, next != value { onChange(next) }
            } onEnded: {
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

/// 重量轉盤的拖曳（CHANGE_20 §3）：只認左右。CHANGE_19 用 SwiftUI 的 DragGesture，手指從轉盤上開始往上滑時整個清單捲不動
/// （和 CHANGE_10 §0-1 圖表的問題一樣）。改成 UIKit 的 pan：手指一開始上下比左右多就失敗，交給清單捲動；
/// 清單的捲動要等它失敗才開始，左右拖曳時清單不會搶走
struct HorizontalDragGesture: UIGestureRecognizerRepresentable {
    /// 左右移動的距離（pt）
    var onChanged: (CGFloat) -> Void
    var onEnded: () -> Void

    func makeUIGestureRecognizer(context: Context) -> HorizontalPanRecognizer {
        HorizontalPanRecognizer()
    }

    func handleUIGestureRecognizerAction(_ recognizer: HorizontalPanRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: onChanged(recognizer.translation(in: recognizer.view).x)
        case .ended, .cancelled: onEnded()
        default: break
        }
    }
}

/// 只認左右的 pan：還沒開始時手指上下移動比左右多（超過 4 pt）就失敗
final class HorizontalPanRecognizer: UIPanGestureRecognizer {
    private var start: CGPoint?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        if start == nil { start = touches.first?.location(in: view) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        if state == .possible, let start, let point = touches.first?.location(in: view) {
            let dx = abs(point.x - start.x), dy = abs(point.y - start.y)
            if dy > 4, dy > dx {
                state = .failed
                return
            }
        }
        super.touchesMoved(touches, with: event)
    }

    override func reset() {
        super.reset()
        start = nil
    }

    /// 清單（捲動視圖）的 pan 要等這個失敗才開始
    override func shouldBeRequiredToFail(by other: UIGestureRecognizer) -> Bool {
        other is UIPanGestureRecognizer && other.view is UIScrollView
    }
}
