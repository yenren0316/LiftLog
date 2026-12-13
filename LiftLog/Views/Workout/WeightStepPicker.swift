import SwiftUI

/// 每格重量的選擇（CHANGE_21 §5-1）：訓練畫面動作卡片的 ⋯ 選單和編輯動作共用。
/// 選項是 RoundingSteps.choices（kg 0.5、1、1.25、2、2.5、5；lbs 1、2.5、5、10），目前的值不在選項裡時多一個它；
/// 「自訂…」打開置中的輸入框（WeightStepCustomAlert）
struct WeightStepPicker: View {
    /// 目前的每格重量（顯示的單位）
    var current: Double
    var unit: WeightUnit
    /// 在 ⋯ 選單的子選單裡：選項直接列出來（打勾的是目前的值）；在表單裡是一列，值在右邊
    var inMenu = false
    var select: (Double) -> Void
    var custom: () -> Void

    var body: some View {
        if inMenu {
            picker.pickerStyle(.inline)
        } else {
            picker.pickerStyle(.menu)
        }
        Button("自訂每格重量…", systemImage: "pencil", action: custom)
    }

    private var picker: some View {
        let options = RoundingSteps.choices(unit: unit)
        let select = select
        return Picker(selection: Binding(get: { current }, set: { select($0) })) {
            ForEach(options + (options.contains(current) ? [] : [current]), id: \.self) { value in
                Text(Self.text(value, unit: unit)).tag(value)
            }
        } label: {
            Label("每格重量", systemImage: "ruler")
            Text(Self.text(current, unit: unit))
        }
    }

    /// 「2.5 kg」
    static func text(_ value: Double, unit: WeightUnit) -> String {
        "\(Units.number(value)) \(unit.symbol)"
    }
}

/// 自訂每格重量的輸入框：置中的 alert，有「取消」。大於 0 的數字才存
struct WeightStepCustomAlert: ViewModifier {
    @Binding var isPresented: Bool
    var unit: WeightUnit
    var save: (Double) -> Void

    @State private var text = ""

    func body(content: Content) -> some View {
        content.alert("自訂每格重量", isPresented: $isPresented) {
            TextField("例如 0.25", text: $text)
                .keyboardType(.decimalPad)
            Button("取消", role: .cancel) { text = "" }
            Button("儲存") {
                if let value = Double(text.replacingOccurrences(of: ",", with: ".")), value > 0, value <= 100 { save(value) }
                text = ""
            }
        } message: {
            Text("重量尺的一格、−／＋ 一次加減多少（\(unit.symbol)）。DE 的建議重量和強度換算表也用它進位。")
        }
    }
}

extension View {
    func weightStepCustomAlert(isPresented: Binding<Bool>, unit: WeightUnit, save: @escaping (Double) -> Void) -> some View {
        modifier(WeightStepCustomAlert(isPresented: isPresented, unit: unit, save: save))
    }
}
