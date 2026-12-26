import SwiftUI

/// 輪替環（CHANGE_19 §2，參考 Moonlitt）：四個日型依輪替順序排在環上，ME 下肢在最上面、順時針。
/// 環上的弧是這一輪走到哪裡；練過的打勾，「下一次」強調色實心，之後的中性色。
/// 點其他日型：環下面預覽它的下次主項（含熟悉日），再點一次或點「下一次」收起
struct RotationRingView: View {
    var nodes: [RotationRing.Node]
    var next: DayType
    @Binding var selected: DayType?

    static let diameter: CGFloat = 196
    static let nodeSize: CGFloat = 52
    private static let lineWidth: CGFloat = 9

    var body: some View {
        let radius = (Self.diameter - Self.nodeSize) / 2
        ZStack {
            Circle()
                .stroke(Theme.field, lineWidth: Self.lineWidth)
                .frame(width: radius * 2, height: radius * 2)
            Circle()
                .trim(from: 0, to: RotationRing.progress(next: next))
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: radius * 2, height: radius * 2)
            VStack(spacing: 1) {
                Text("下一次").font(.caption).foregroundStyle(Theme.textSecondary)
                Text(next.title).font(.title2.weight(.heavy)).fontDesign(.rounded)
                Text(RotationRing.position(next: next)).font(.caption2).foregroundStyle(Theme.textSecondary)
            }
            .accessibilityElement(children: .combine)
            ForEach(Array(nodes.enumerated()), id: \.element.id) { index, node in
                let angle = Angle.degrees(-90 + 90 * Double(index))
                nodeButton(node)
                    .offset(x: radius * cos(angle.radians), y: radius * sin(angle.radians))
            }
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func nodeButton(_ node: RotationRing.Node) -> some View {
        let isNext = node.mark == .next
        let isSelected = selected == node.dayType
        let words = node.dayType.title.split(separator: " ").map(String.init)
        return Button {
            withAnimation(.tap) { selected = isNext || isSelected ? nil : node.dayType }
        } label: {
            VStack(spacing: 0) {
                Text(words.first ?? "").font(.caption2.weight(.heavy)).fontDesign(.rounded)
                Text(words.last ?? "").font(.caption.weight(.bold))
            }
            .foregroundStyle(isNext ? Theme.onAccent : node.mark == .done ? Theme.textPrimary : Theme.textSecondary)
            .frame(width: Self.nodeSize, height: Self.nodeSize)
            .background(isNext ? Theme.accent : Theme.field, in: .circle)
            .shadow(color: isNext ? Theme.accent.opacity(0.5) : .clear, radius: 10)
            .overlay(alignment: .topTrailing) {
                if node.mark == .done {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(Theme.background)
                        .frame(width: 18, height: 18)
                        .background(Theme.textPrimary, in: .circle)
                        .offset(x: 3, y: -3)
                }
            }
            .overlay {
                if isSelected { Circle().strokeBorder(Theme.textPrimary, lineWidth: 2).padding(-5) }
            }
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(node.dayType.title)
        .accessibilityValue(node.mark == .next ? "下一次" : node.mark == .done ? "這一輪練過" : "這一輪還沒練")
        .accessibilityHint(isNext ? "" : "預覽下次主項")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("ringNode-\(node.dayType.rawValue)")
    }
}

/// 環下面的預覽：「預覽 ME 下肢 下次 前蹲舉・熟悉日」
struct RotationPreview: View {
    var node: RotationRing.Node

    var body: some View {
        HStack(spacing: 6) {
            Text("預覽").foregroundStyle(Theme.textSecondary)
            Text(node.dayType.title).fontWeight(.bold)
            Text("下次").foregroundStyle(Theme.textSecondary)
            Text(node.nextMain).fontWeight(.bold).lineLimit(1).minimumScaleFactor(0.8)
        }
        .font(.subheadline)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.field, in: .rect(cornerRadius: Metrics.buttonRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ringPreview")
    }
}
