import Foundation
import Testing
@testable import LiftLog

/// CHANGE_21 §1-3、§5-2：面板的欄位、−／＋、直接輸入
struct SetPanelTests {
    @Test func everyKindOfSetHasAPanel() {
        let weight = SetPanel.layout(logType: .weight, equipment: .barbell, weightStep: 2.5)
        #expect(weight.primary.field == .weight && weight.primary.step == 2.5 && weight.primary.range.lowerBound == 0)
        #expect(weight.secondary.map(\.field) == [.reps])
        // 負重量（輔助引體向上：重量型、自重器材）：尺可以到負的
        let negative = SetPanel.layout(logType: .weight, equipment: .bodyweight, weightStep: 1)
        #expect(negative.primary.field == .weight && negative.primary.range.lowerBound < 0)
        let assisted = SetPanel.layout(logType: .assisted, equipment: .machine, weightStep: 1)
        #expect(assisted.primary.field == .weight && assisted.secondary.map(\.field) == [.reps])
        let bodyweight = SetPanel.layout(logType: .bodyweight, equipment: .bodyweight, weightStep: 1)
        #expect(bodyweight.primary.field == .reps && bodyweight.secondary.map(\.field) == [.weight])
        #expect(bodyweight.secondary[0].range.lowerBound == 0)
        let timed = SetPanel.layout(logType: .timed, equipment: .bodyweight, weightStep: 1)
        #expect(timed.primary.field == .seconds && timed.primary.step == 5 && timed.secondary.map(\.field) == [.weight])
        let cardio = SetPanel.layout(logType: .cardio, equipment: .machine, weightStep: 1)
        #expect(cardio.primary.field == .minutes && cardio.secondary.map(\.field) == [.incline, .speed])
    }

    @Test func valuesRoundTripThroughTheDisplayUnit() {
        var values = SetValues(weightKg: 60, reps: 5)
        #expect(SetPanel.value(.weight, of: values, unit: .kg) == 60)
        values = SetPanel.setting(.weight, to: 135, in: values, unit: .lbs)
        #expect(abs((values.weightKg ?? 0) - 61.235) < 0.01)
        #expect(SetPanel.value(.weight, of: values, unit: .lbs) == 135)
        values = SetPanel.setting(.reps, to: 7.6, in: values, unit: .kg)
        #expect(values.reps == 8)
        values = SetPanel.setting(.speed, to: 6.5, in: values, unit: .kg)
        #expect(values.speed == 6.5 && SetPanel.value(.speed, of: values, unit: .kg) == 6.5)
        #expect(SetPanel.value(.minutes, of: values, unit: .kg) == nil)
    }

    @Test func stepsSnapToTheGridAndStayInRange() {
        let weight = SetPanel.layout(logType: .weight, equipment: .barbell, weightStep: 2.5).primary
        // 直接輸入的 31.8：走一格才對齊格子
        #expect(SetPanel.moved(31.8, by: 1, field: weight) == 32.5)
        #expect(SetPanel.moved(31.8, by: -1, field: weight) == 30)
        #expect(SetPanel.moved(31.8, by: 0, field: weight) == 31.8)
        #expect(SetPanel.moved(nil, by: 1, field: weight) == 2.5)
        #expect(SetPanel.moved(0, by: -1, field: weight) == 0)
        let reps = SetPanel.layout(logType: .weight, equipment: .barbell, weightStep: 2.5).secondary[0]
        #expect(SetPanel.moved(1, by: -1, field: reps) == 1)
        #expect(SetPanel.moved(nil, by: 1, field: reps) == 1)
        let speed = SetPanel.layout(logType: .cardio, equipment: .machine, weightStep: 1).secondary[1]
        #expect(SetPanel.moved(6.4, by: 1, field: speed) == 6.5)
        let seconds = SetPanel.layout(logType: .timed, equipment: .bodyweight, weightStep: 1).primary
        #expect(SetPanel.moved(45, by: 1, field: seconds) == 50)
    }

    @Test func directInputKeepsTheValue() {
        #expect(SetPanel.parse("31.8", field: .weight) == 31.8)
        #expect(SetPanel.parse("31,8", field: .weight) == 31.8)
        #expect(SetPanel.parse("-20", field: .weight) == -20)
        #expect(SetPanel.parse("−20", field: .weight) == -20)
        #expect(SetPanel.parse("", field: .weight) == nil)
        #expect(SetPanel.parse("-", field: .weight) == nil)
        #expect(SetPanel.parse("8", field: .reps) == 8)
        #expect(SetPanel.parse("0", field: .reps) == nil)
        #expect(SetPanel.parse("0", field: .incline) == 0)
        #expect(SetPanel.parse("45", field: .seconds) == 45)
        #expect(SetPanel.text(31.8) == "31.8" && SetPanel.text(nil) == "—")
    }

    @Test func labels() {
        let weight = SetPanel.layout(logType: .weight, equipment: .barbell, weightStep: 2.5).primary
        #expect(SetPanel.stepLabel(weight, up: true, unit: .kg) == "加 2.5 kg")
        #expect(SetPanel.unitLabel(.weight, logType: .assisted, unilateral: false, unit: .kg, equipment: .machine) == "輔助 kg")
        #expect(SetPanel.unitLabel(.reps, logType: .bodyweight, unilateral: true, unit: .kg, equipment: .bodyweight) == "下／邊")
        #expect(SetPanel.spoken(45, field: .seconds, unit: .kg) == "45 秒")
        #expect(SetPanel.spoken(nil, field: .weight, unit: .kg) == "沒有")
    }
}
