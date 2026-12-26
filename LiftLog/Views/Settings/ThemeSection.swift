import SwiftUI

/// 三款主題各用自己的顏色畫一張小預覽，點了就換（CHANGE_23 §4）
struct ThemeSection: View {
    @AppStorage(AppTheme.storageKey) private var theme: AppTheme = .defaultTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("主題", systemImage: "paintpalette.fill").font(.headline)
            HStack(spacing: 10) {
                ForEach(AppTheme.allCases) { option in
                    Button { theme = option } label: { ThemeSwatch(option: option, isSelected: theme == option) }
                        .buttonStyle(.pressable)
                        .accessibilityLabel(option.title)
                        .accessibilityAddTraits(theme == option ? .isSelected : [])
                        .accessibilityIdentifier("theme-\(option.rawValue)")
                }
            }
        }
        .card(padding: Metrics.cardPadding)
    }
}

/// 一款主題的縮圖：頁面底色上的一張卡片，有數字、部位色的長條、完成的勾號和主要按鈕。
/// 顏色直接讀這款主題的 palette，不是目前的主題
private struct ThemeSwatch: View {
    var option: AppTheme
    var isSelected: Bool

    var body: some View {
        let palette = option.palette
        VStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    Text("60").font(.system(size: 20, weight: .bold)).foregroundStyle(Color(hex: palette.textPrimary))
                    Text("kg").font(.system(size: 11)).foregroundStyle(Color(hex: palette.textSecondary))
                    Spacer(minLength: 0)
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 13)).foregroundStyle(Color(hex: palette.done))
                }
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach([12, 20, 16, 26], id: \.self) { height in
                        VStack(spacing: 0) {
                            Color(hex: palette.upperBody)
                            Color(hex: palette.lowerBody)
                        }
                        .frame(height: height)
                        .clipShape(.rect(cornerRadius: 2))
                    }
                }
                .frame(height: 26, alignment: .bottom)
                Text("完成")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color(hex: palette.onAccent))
                    .frame(maxWidth: .infinity, minHeight: 24)
                    .background(Color(hex: palette.accent), in: .capsule)
            }
            .padding(8)
            .background(Color(hex: palette.card), in: .rect(cornerRadius: Metrics.buttonRadius - 6))
            .padding(6)
            .background(Color(hex: palette.background), in: .rect(cornerRadius: Metrics.buttonRadius))
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.buttonRadius)
                    .strokeBorder(isSelected ? Theme.accent : Theme.separator, lineWidth: isSelected ? 2 : 1)
            }
            HStack(spacing: 4) {
                if isSelected { Image(systemName: "checkmark") }
                Text(option.title)
            }
            .font(.footnote.weight(isSelected ? .bold : .regular))
            .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .contentShape(.rect)
    }
}
