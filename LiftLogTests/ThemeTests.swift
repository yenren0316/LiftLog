import Foundation
import SwiftUI
import UIKit
import Testing
@testable import LiftLog

struct ThemeTests {
    @Test func everyThemeHasEveryToken() {
        #expect(AppTheme.allCases.count == 3)
        for theme in AppTheme.allCases {
            let tokens = theme.palette.tokens
            #expect(tokens.count == 16, "\(theme)")
            #expect(Set(tokens.map(\.name)).count == 16, "\(theme)")
            #expect(tokens.allSatisfy { $0.hex <= 0xFFFFFF }, "\(theme)")
        }
    }

    @Test func paletteValuesFollowTheSpecOrder() {
        let mist = AppTheme.mist.palette
        #expect(mist.background == 0x09090C && mist.accent == 0x8C98FF && mist.danger == 0xF58787)
        #expect(mist.lowerBody == 0x78D6CC && mist.upperBody == 0xF3A873 && mist.pressed == 0x38383E)
        #expect(AppTheme.ivory.palette.accent == 0xF4F3FA && AppTheme.ember.palette.accent == 0xFF9130)
        #expect(Set(AppTheme.allCases.map(\.palette.accent)).count == AppTheme.allCases.count)
        #expect(Set(AppTheme.allCases.map(\.title)).count == AppTheme.allCases.count)
    }

    /// 色相（0–360）和彩度（HSV）
    static func hsv(_ hex: UInt32) -> (hue: Double, saturation: Double) {
        let r = Double((hex >> 16) & 0xFF) / 255, g = Double((hex >> 8) & 0xFF) / 255, b = Double(hex & 0xFF) / 255
        let maxV = max(r, g, b), minV = min(r, g, b), delta = maxV - minV
        guard delta > 0 else { return (0, 0) }
        var hue: Double
        if maxV == r { hue = (g - b) / delta } else if maxV == g { hue = (b - r) / delta + 2 } else { hue = (r - g) / delta + 4 }
        hue = (hue * 60).truncatingRemainder(dividingBy: 360)
        return (hue < 0 ? hue + 360 : hue, delta / maxV)
    }

    /// 兩個顏色的色相差（0–180）
    static func hueGap(_ a: UInt32, _ b: UInt32) -> Double {
        let gap = abs(hsv(a).hue - hsv(b).hue)
        return min(gap, 360 - gap)
    }

    static func brightness(_ hex: UInt32) -> Double {
        let r = Double((hex >> 16) & 0xFF), g = Double((hex >> 8) & 0xFF), b = Double(hex & 0xFF)
        return (0.299 * r + 0.587 * g + 0.114 * b) / 255
    }

    /// WCAG 2 的對比度
    static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        func luminance(_ hex: UInt32) -> Double {
            func channel(_ v: UInt32) -> Double {
                let c = Double(v) / 255
                return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channel((hex >> 16) & 0xFF) + 0.7152 * channel((hex >> 8) & 0xFF) + 0.0722 * channel(hex & 0xFF)
        }
        let (la, lb) = (luminance(a), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// 系統色在某個外觀下的 0xRRGGBB（App 固定深色；increased 是系統的「增加對比」）
    @MainActor
    static func resolved(_ color: UIColor, increased: Bool = false) -> UInt32 {
        let traits = UITraitCollection { traits in
            traits.userInterfaceStyle = .dark
            traits.accessibilityContrast = increased ? .high : .normal
        }
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        color.resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> UInt32 { UInt32((min(max(v, 0), 1) * 255).rounded()) }
        return byte(r) << 16 | byte(g) << 8 | byte(b)
    }

    @Test func everyAccentHasEnoughContrast() {
        for theme in AppTheme.allCases {
            let p = theme.palette
            #expect(Self.contrast(p.onAccent, p.accent) >= 4.5)
            for background in [p.background, p.card, p.field] {
                #expect(Self.contrast(p.accent, background) >= 4.5)
            }
        }
    }

    /// 畫面用的 token 和日曆、長條的顏色都是目前主題的部位色；「增加對比」時換成較亮的版本
    @MainActor
    @Test func bodyColorsFollowTheCurrentTheme() {
        let palette = AppTheme.load().palette
        #expect(Self.resolved(UIColor(Theme.lowerBody)) == palette.lowerBody)
        #expect(Self.resolved(UIColor(Theme.upperBody)) == palette.upperBody)
        #expect(DayRegion.lower.swatch == .solid(.lower) && DayRegion.upper.swatch == .solid(.upper))
        #expect(DayRegion.full.swatch == .split(.lower, .upper) && DayRegion.cardio.swatch == .neutral)
        for part in BodyPart.allCases {
            #expect(Self.resolved(part.uiColor, increased: true) == part.hex(in: palette, highContrast: true), "\(part)")
        }
    }

    /// CHANGE_14 §2：下肢和上肢的色相至少差 60 度；兩色和卡片背景的對比度至少 3:1（非文字元素），一般和「增加對比」都是
    @Test func bodyColorsAreDistinctAndVisibleOnCards() {
        for theme in AppTheme.allCases {
            let p = theme.palette
            for high in [false, true] {
                let (lower, upper) = (BodyPart.lower.hex(in: p, highContrast: high), BodyPart.upper.hex(in: p, highContrast: high))
                #expect(Self.hueGap(lower, upper) >= 60, "\(theme) 增加對比 \(high)：差 \(Self.hueGap(lower, upper)) 度")
                for body in [lower, upper] {
                    #expect(Self.contrast(body, p.card) >= 3, "\(theme) 增加對比 \(high)")
                }
            }
            for part in BodyPart.allCases {
                #expect(Self.contrast(part.hex(in: p, highContrast: true), p.card) > Self.contrast(part.hex(in: p), p.card), "\(theme)")
            }
        }
    }

    /// CHANGE_24 §1：卡片裡的按鈕和方塊和卡片同心——內圓角 = 外圓角 − 內距
    @MainActor
    @Test func innerCornersAreConcentricWithTheCard() {
        #expect(Theme.cardRadius - Metrics.cardPadding == Metrics.buttonRadius)
        #expect(Theme.cardRadius == 32 && Metrics.cardPadding == 16 && Metrics.buttonRadius == 16)
    }

    /// 完成、提醒、刪除的文字和圖示在卡片上看得清楚
    @Test func statusColorsHaveEnoughContrast() {
        for theme in AppTheme.allCases {
            let p = theme.palette
            for color in [p.done, p.warning, p.danger] { #expect(Self.contrast(color, p.card) >= 4.5, "\(theme)") }
        }
    }

    /// 開關的圓鈕是白色：打開時的底色要看得到圓鈕，只有象牙白需要換成較暗的顏色
    @Test func switchKnobIsVisibleInEveryTheme() {
        for theme in AppTheme.allCases {
            let p = theme.palette
            #expect(Self.contrast(p.switchOn, 0xFFFFFF) >= 1.5, "\(theme)")
            #expect((p.switchOn == p.accent) == (theme != .ivory), "\(theme)")
        }
    }

    /// CHANGE_13 §3：次要文字和背景（頁面、卡片、輸入框）的對比度至少 4.5:1
    @Test func secondaryTextHasEnoughContrast() {
        for theme in AppTheme.allCases {
            let p = theme.palette
            for (name, background) in [("background", p.background), ("card", p.card), ("field", p.field)] {
                let ratio = Self.contrast(p.textSecondary, background)
                #expect(ratio >= 4.5, "\(theme) textSecondary 在 \(name) 上只有 \(ratio):1")
            }
        }
    }

    @Test func storedIDsIncludingLegacyThemes() throws {
        for theme in AppTheme.allCases { #expect(AppTheme(stored: theme.rawValue) == theme) }
        // 舊版的主題換成強調色相近的
        for raw in ["graphiteOrange", "warmSand"] { #expect(AppTheme(known: raw) == .ember, "\(raw)") }
        for raw in ["graphiteSilver", "pureBlack"] { #expect(AppTheme(known: raw) == .ivory, "\(raw)") }
        for raw in ["midnightMint", "graphiteBlue", "graphitePurple", "graphitePink", "graphiteCyan", "midnightBlue", "coolGray"] {
            #expect(AppTheme(known: raw) == .mist, "\(raw)")
        }
        // 沒有或不認得：用預設
        #expect(AppTheme(known: "nonsense") == nil)
        #expect(AppTheme(stored: nil) == .defaultTheme && AppTheme(stored: "nonsense") == .defaultTheme)

        let defaults = try #require(UserDefaults(suiteName: "ThemeTests.\(UUID().uuidString)"))
        #expect(AppTheme.load(defaults) == .defaultTheme)
        defaults.set(AppTheme.ember.rawValue, forKey: AppTheme.storageKey)
        #expect(AppTheme.load(defaults) == .ember)
    }

    @Test func migratesLegacySettings() throws {
        let defaults = try #require(UserDefaults(suiteName: "ThemeTests.\(UUID().uuidString)"))
        // 沒設定過：維持沒有設定（用預設主題）
        AppTheme.migrateLegacySettings(defaults)
        #expect(defaults.string(forKey: AppTheme.storageKey) == nil)

        // 固定主題
        defaults.set("pureBlack", forKey: AppTheme.storageKey)
        AppTheme.migrateLegacySettings(defaults)
        #expect(defaults.string(forKey: AppTheme.storageKey) == "ivory")

        // 跟隨系統外觀：用當時的深色主題，舊設定刪掉
        defaults.set("warmSand", forKey: AppTheme.storageKey)
        defaults.set(true, forKey: "theme.followSystem")
        defaults.set("midnightBlue", forKey: "theme.dark")
        defaults.set("coolGray", forKey: "theme.light")
        AppTheme.migrateLegacySettings(defaults)
        #expect(defaults.string(forKey: AppTheme.storageKey) == "mist")
        #expect(defaults.object(forKey: "theme.followSystem") == nil)
        #expect(defaults.object(forKey: "theme.dark") == nil && defaults.object(forKey: "theme.light") == nil)

        // 再跑一次不會變
        AppTheme.migrateLegacySettings(defaults)
        #expect(defaults.string(forKey: AppTheme.storageKey) == "mist")
    }
}

/// iPhone 上 SwiftUI 會在背景的繪製執行緒取色、計算動畫；這些程式碼不能要求在主執行緒（曾因此閃退）
@MainActor
struct OffMainThreadRenderingTests {
    @Test func themeColorsResolveOffTheMainThread() async {
        let colors = [Theme.background, Theme.card, Theme.accent, Theme.done, Theme.textPrimary]
        let resolved = await Task.detached {
            colors.map { UIColor($0).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)) }
        }.value
        #expect(resolved.count == colors.count)
    }

    @Test func shakeEffectComputesOffTheMainThread() async {
        let transform = await Task.detached {
            Shake(animatableData: 0.125).effectValue(size: CGSize(width: 100, height: 40)).m31
        }.value
        #expect(abs(transform - 8) < 0.001)
    }

    /// CHANGE_19 §1：實體按鈕的唇邊每個主題都有，是同一個強調色的暗版（看得出是按鈕的厚度），也和頁面、卡片底色分得開
    @Test func accentLipIsADarkerAccentInEveryTheme() {
        for theme in AppTheme.allCases {
            let p = theme.palette
            #expect(ThemeTests.brightness(p.accent) - ThemeTests.brightness(p.accentLip) >= 0.15, "\(theme)")
            #expect(p.accentLip != p.background && p.accentLip != p.card, "\(theme)")
            #expect(ThemeTests.contrast(p.accentLip, p.card) >= 1.3, "\(theme)")
            // 同一個色相：每個色版都是強調色的 62%
            let a = [(p.accent >> 16) & 0xFF, (p.accent >> 8) & 0xFF, p.accent & 0xFF]
            let l = [(p.accentLip >> 16) & 0xFF, (p.accentLip >> 8) & 0xFF, p.accentLip & 0xFF]
            #expect(zip(a, l).allSatisfy { abs(Double($1) - Double($0) * 0.62) <= 0.5 }, "\(theme)")
        }
        #expect(AppTheme.mist.palette.accentLip == 0x575E9E)
    }

    /// CHANGE_10 §4：按壓色比卡片亮、和輸入框分得開，每個主題都有
    @Test func pressedIsVisibleOnCards() {
        for theme in AppTheme.allCases {
            let p = theme.palette
            #expect(ThemeTests.brightness(p.pressed) - ThemeTests.brightness(p.card) >= 0.06, "\(theme)")
            #expect(p.pressed != p.field && p.pressed != p.separator, "\(theme)")
        }
    }
}
