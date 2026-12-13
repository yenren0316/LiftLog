import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// 「目前這組」（CHANGE_19 §3，CHANGE_21 §1 起是進行中訓練唯一的輸入）：目前的動作卡片裡，一組的大字、重量尺（兩旁 −、＋）、
/// 其他的值各一列 −、＋，和實體按鈕「完成第 N 組」。上面是這個動作每一組的圓點（CHANGE_20 §3），CHANGE_21 起圓點是導覽：
/// 點已完成的圓點切到那一組（「更新第 N 組」「取消完成」「刪除這組」），點還沒做的切到那一組先調整，最後的「＋」新增一組。
/// 最下面是「接下來」（下一個動作）。五種組都能輸入（SetPanel：重量型、輔助型、自重、計時、跑步機）。
/// 這個 View 只畫畫面，值和動作由 WorkoutEditor 傳進來：完成和即時動態的「完成這組」同一個函式（WorkoutService.complete）
struct CurrentSetPanel: View {
    /// 進度圓點的一顆：組號、完成了沒有、是不是面板現在這一組
    struct Dot: Identifiable {
        var id: UUID
        var label: String
        var isDone: Bool
        var isShown: Bool
    }

    /// 接下來的動作：名稱、「3 組・上次 45 kg」
    struct UpNext {
        var name: String
        var detail: String
        var open: () -> Void
    }

    /// 面板現在這一組是哪一種
    enum Mode {
        /// 下一組（這個動作第一個沒打勾的組）
        case next
        /// 點了還沒做的圓點
        case upcoming
        /// 點了已完成的圓點：「更新第 N 組」「取消完成」「刪除這組」
        case done
        /// 這個動作的組都完成了，沒有點圓點
        case allDone
    }

    /// 面板現在這一組的組號（「3」「W」「M」）
    var number: String
    var mode: Mode
    /// 這個動作每一組（依順序）
    var dots: [Dot]
    /// 上一次「55 × 8」；沒有時 nil
    var previous: String?
    var upNext: UpNext?
    var layout: SetPanel.Layout
    /// 這一組的值：已填的值，沒填時是灰字預填（CHANGE_21 §2：一律是主要文字色，就是按下完成後會記錄的數字）；
    /// 已完成的組是那一組的值（改了還沒按「更新」的也在這裡）
    var values: SetValues
    var logType: LogType
    var equipment: Equipment
    var unilateral: Bool
    var unit: WeightUnit
    var canComplete: Bool
    var select: (UUID) -> Void
    var addSet: () -> Void
    /// 改這一組的一個值（顯示的單位）
    var setValue: (SetField, Double?) -> Void
    /// 「完成第 N 組」或「更新第 N 組」
    var complete: () -> Void
    var uncomplete: () -> Void
    var delete: () -> Void

    @State private var confirmingDelete = false

    private var allowsNegative: Bool { SetLogic.allowsNegativeLoad(logType: logType, equipment: equipment) }

    var body: some View {
        VStack(spacing: 12) {
            header
            if mode == .allDone {
                Text("這個動作的 \(dots.count) 組都完成了。點圓點可以修改，按 ＋ 再加一組。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                primaryValue
                primaryAdjuster
                ForEach(layout.secondary, id: \.field) { secondaryRow($0) }
                buttons
            }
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
        .sensoryFeedback(.selection, trigger: values.reps)
        .sensoryFeedback(.selection, trigger: values.seconds)
        .sensoryFeedback(.selection, trigger: values.minutes)
        .alert("刪除第 \(number) 組？", isPresented: $confirmingDelete) {
            Button("刪除", role: .destructive, action: delete)
            Button("取消", role: .cancel) {}
        } message: {
            Text("這一組的數字會一起刪除。")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("currentSetPanel")
    }

    // MARK: - 上面：標題和圓點

    private var title: String {
        switch mode {
        case .next: "目前這組"
        case .upcoming: "第 \(number) 組"
        case .done: "第 \(number) 組・已完成"
        case .allDone: "這個動作完成了"
        }
    }

    /// 標題和圓點（最後是「＋」）：圓點在同一列的右邊，放不下時換到下一行
    private var header: some View {
        let title = Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            .accessibilityIdentifier("panelTitle")
        return ViewThatFits(in: .horizontal) {
            HStack {
                title
                Spacer(minLength: 8)
                SetDots(dots: dots, wraps: false, select: select, add: addSet)
            }
            VStack(alignment: .leading, spacing: 8) {
                title
                SetDots(dots: dots, wraps: true, select: select, add: addSet)
            }
        }
    }

    // MARK: - 主要的值：大字和重量尺

    private var primaryValue: some View {
        let field = layout.primary.field
        return HStack(alignment: .lastTextBaseline, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                PanelNumberInput(value: SetPanel.value(field, of: values, unit: unit), field: field, allowsNegative: allowsNegative,
                                 font: .system(size: 60, weight: .heavy, design: .rounded),
                                 label: SetPanel.unitLabel(field, logType: logType, unilateral: unilateral, unit: unit, equipment: equipment),
                                 unit: unit) { setValue(field, $0) }
                    .accessibilityIdentifier("panel-\(field)")
                Text(SetPanel.unitLabel(field, logType: logType, unilateral: unilateral, unit: unit, equipment: equipment))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 8)
            if let previous {
                VStack(alignment: .trailing, spacing: 0) {
                    Text("上一次").font(.caption)
                    Text(previous).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                }
                .foregroundStyle(Theme.textSecondary)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("上一次 \(previous)")
                .accessibilityIdentifier("previousSet")
            }
        }
    }

    private var primaryAdjuster: some View {
        let field = layout.primary
        let value = SetPanel.value(field.field, of: values, unit: unit)
        return HStack(spacing: 8) {
            stepButton("minus", label: SetPanel.stepLabel(field, up: false, unit: unit)) { move(field, value, by: -1) }
            WeightDialView(value: value ?? 0, step: field.step, range: field.range, major: field.majorEvery,
                           label: Self.rulerLabel(field.field),
                           spokenValue: { SetPanel.spoken($0, field: field.field, unit: unit) }) { setValue(field.field, $0) }
            stepButton("plus", label: SetPanel.stepLabel(field, up: true, unit: unit)) { move(field, value, by: 1) }
        }
    }

    /// 重量尺的名稱（VoiceOver）
    static func rulerLabel(_ field: SetField) -> String {
        switch field {
        case .weight: "重量尺"
        case .reps: "次數尺"
        case .seconds: "秒數尺"
        case .minutes: "分鐘尺"
        case .incline: "坡度尺"
        case .speed: "速度尺"
        }
    }

    // MARK: - 其他的值：一列 −、＋

    private func secondaryRow(_ field: SetPanel.Field) -> some View {
        let value = SetPanel.value(field.field, of: values, unit: unit)
        return HStack {
            Text(SetPanel.rowTitle(field.field, unilateral: unilateral, unit: unit)).font(.headline)
            Spacer()
            stepButton("minus", label: SetPanel.stepLabel(field, up: false, unit: unit)) { move(field, value, by: -1) }
            PanelNumberInput(value: value, field: field.field, allowsNegative: false,
                             font: .system(size: 30, weight: .heavy, design: .rounded),
                             label: SetPanel.rowTitle(field.field, unilateral: unilateral, unit: unit), unit: unit) {
                setValue(field.field, $0)
            }
            .frame(minWidth: 52)
            .accessibilityIdentifier("panel-\(field.field)")
            stepButton("plus", label: SetPanel.stepLabel(field, up: true, unit: unit)) { move(field, value, by: 1) }
        }
    }

    // MARK: - 按鈕

    @ViewBuilder private var buttons: some View {
        switch mode {
        case .done:
            VStack(spacing: 10) {
                PrimaryButton(title: "更新第 \(number) 組", isEnabled: canComplete, action: complete)
                    .accessibilityIdentifier("completeCurrentSet")
                HStack(spacing: 12) {
                    PrimaryButton(title: "取消完成", prominent: false, action: uncomplete)
                        .accessibilityIdentifier("uncompleteSet")
                    deleteButton
                }
            }
        case .upcoming:
            VStack(spacing: 6) {
                PrimaryButton(title: completeTitle, isEnabled: canComplete, action: complete)
                    .accessibilityIdentifier("completeCurrentSet")
                deleteButton.frame(maxWidth: .infinity, alignment: .trailing)
            }
        case .next, .allDone:
            PrimaryButton(title: completeTitle, isEnabled: canComplete, action: complete)
                .accessibilityIdentifier("completeCurrentSet")
        }
    }

    private var deleteButton: some View {
        Button("刪除這組") { confirmingDelete = true }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.danger)
            .padding(.horizontal, 8)
            .frame(minHeight: 44)
            .buttonStyle(.pressable)
            .accessibilityIdentifier("deleteSet")
    }

    /// 「完成第 3 組・50 kg × 5」（值的寫法和即時動態同一個 SetFormat.single）
    private var completeTitle: String {
        (["完成第 \(number) 組"] + [SetFormat.single(values, logType: logType, unit: unit)].compactMap { $0 }).joined(separator: "・")
    }

    private func move(_ field: SetPanel.Field, _ value: Double?, by steps: Int) {
        setValue(field.field, SetPanel.moved(value, by: steps, field: field))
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

/// 面板上的數字：平常顯示值（主要文字色，CHANGE_21 §2），點一下用數字鍵盤直接輸入（CHANGE_21 §5-2）。
/// 輸入時框是空的、灰字是原本的值；輸入的值原樣寫進那一組，沒輸入就收起時不改。
/// 重量可以打小數點；可以記負數的動作（輔助引體向上）用有負號的鍵盤
struct PanelNumberInput: View {
    var value: Double?
    var field: SetField
    var allowsNegative: Bool
    var font: Font
    /// VoiceOver 的名稱：「kg」「次數」
    var label: String
    var unit: WeightUnit
    var onInput: (Double) -> Void

    @FocusState private var focused: Bool
    @State private var text = ""

    var body: some View {
        TextField("", text: $text, prompt: Text(SetPanel.text(value))
            .foregroundStyle(focused ? Theme.textSecondary.opacity(0.55) : Theme.textPrimary))
            .font(font)
            .monospacedDigit()
            .foregroundStyle(Theme.textPrimary)
            .keyboardType(keyboard)
            .focused($focused)
            .fixedSize()
            .lineLimit(1)
            .onChange(of: focused) { text = "" }
            .onChange(of: text) { _, new in
                guard focused, let number = SetPanel.parse(new, field: field) else { return }
                onInput(number)
            }
            .accessibilityLabel(label)
            .accessibilityValue(SetPanel.spoken(value, field: field, unit: unit))
    }

    private var keyboard: UIKeyboardType {
        if field == .weight, allowsNegative { return .numbersAndPunctuation }
        return field.isDecimal ? .decimalPad : .numberPad
    }
}

/// 這個動作每一組的進度圓點（CHANGE_20 §3）和最後的「＋」（CHANGE_21 §1-2）：完成的是 done 色加勾勾，面板現在這一組強調色的外框，
/// 其他的中性色；每顆寫組號（熱身 W、MAX M），不只靠顏色。點一下切到那一組
private struct SetDots: View {
    var dots: [CurrentSetPanel.Dot]
    /// 放不下一列時換行（在標題下面）
    var wraps: Bool
    var select: (UUID) -> Void
    var add: () -> Void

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

    @ViewBuilder private var cells: some View {
        ForEach(dots) { dot in
            Button { select(dot.id) } label: {
                ZStack {
                    if dot.isDone {
                        Circle().fill(Theme.done)
                        Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(Theme.background)
                        if dot.isShown { Circle().stroke(Theme.accent, lineWidth: 2.5).padding(-3) }
                    } else if dot.isShown {
                        Circle().fill(Theme.background)
                        Circle().strokeBorder(Theme.accent, lineWidth: 2.5)
                        Text(dot.label).font(.footnote.weight(.heavy)).fontDesign(.rounded)
                    } else {
                        Circle().fill(Theme.field)
                        Text(dot.label).font(.footnote.weight(.bold)).fontDesign(.rounded).foregroundStyle(Theme.textSecondary)
                    }
                }
                .frame(width: Self.size, height: Self.size)
                .contentShape(.circle)
            }
            .buttonStyle(.pressable(scale: 0.85))
            .accessibilityLabel("第 \(dot.label) 組")
            .accessibilityValue(dot.isDone ? "已完成" : dot.isShown ? "目前這組" : "還沒做")
            .accessibilityAddTraits(dot.isShown ? .isSelected : [])
        }
        Button(action: add) {
            Image(systemName: "plus")
                .font(.footnote.weight(.heavy))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: Self.size, height: Self.size)
                .overlay(Circle().strokeBorder(Theme.separator, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2])))
                .contentShape(.circle)
        }
        .buttonStyle(.pressable(scale: 0.85))
        .accessibilityLabel("新增一組")
        .accessibilityIdentifier("addSetDot")
    }
}

/// 重量尺（CHANGE_19 §3 的重量轉盤）：左右拖曳，刻度跟著手指走，每過一格換一個值（selection 觸覺）；放開後刻度回到格子上。
/// 中間是強調色的指針。VoiceOver 是可調整的控制（上下滑一次一格）
struct WeightDialView: View {
    /// 顯示的單位（重量依設定是 kg 或 lbs；CHANGE_21 起秒數、分鐘、自重的次數也用這把尺）
    var value: Double
    var step: Double
    var range: ClosedRange<Double>
    /// 長刻度的間隔
    var major: Double
    /// VoiceOver 的名稱（「重量尺」）和念出來的值
    var label: String
    var spokenValue: (Double) -> String
    var onChange: (Double) -> Void

    @State private var dragStart: Double?
    @State private var residual: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let mid = geo.size.width / 2
            let count = Int(mid / WeightDial.spacing) + 2
            ZStack(alignment: .topLeading) {
                ForEach(WeightDial.ticks(around: value, step: step, count: count, range: range, major: major), id: \.offset) { tick in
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
                    #if DEBUG
                    HitchMeter.shared.begin()
                    #endif
                }
                let steps = WeightDial.steps(translation: translation)
                residual = translation + CGFloat(steps) * WeightDial.spacing
                guard let start = dragStart else { return }
                let next = WeightDial.value(start: start, steps: steps, step: step, range: range)
                if steps != 0, next != value {
                    #if DEBUG
                    let done = HitchMeter.shared.step()
                    onChange(next)
                    done()
                    #else
                    onChange(next)
                    #endif
                }
            } onEnded: {
                #if DEBUG
                // 放開後刻度回到格子上的動畫也算進去
                Task {
                    try? await Task.sleep(for: .seconds(0.3))
                    HitchMeter.shared.end()
                }
                #endif
                dragStart = nil
                withAnimation(.snappy(duration: 0.2)) { residual = 0 }
            }
        )
        .sensoryFeedback(.selection, trigger: value)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(spokenValue(value))
        .accessibilityAdjustableAction { direction in
            onChange(WeightDial.value(start: value, steps: direction == .increment ? 1 : -1, step: step, range: range))
        }
        .accessibilityIdentifier("ruler")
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
