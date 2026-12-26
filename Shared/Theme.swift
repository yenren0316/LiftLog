import SwiftUI
import UIKit

// 配色系統（CHANGE_04 第 6 節）：所有顏色都集中在這個檔案，畫面只用 Theme 的 token。
// 這個檔案在 Shared 資料夾，App 和小工具（CHANGE_05）共用；畫面元件在 App 的 Theme/Components.swift。

/// 一個主題的 14 個顏色（0xRRGGBB）
nonisolated struct Palette: Equatable, Sendable {
    /// 頁面底色
    var background: UInt32
    /// 卡片與分區
    var card: UInt32
    /// 輸入框和未選取的 chip
    var field: UInt32
    /// 分隔線
    var separator: UInt32
    var textPrimary: UInt32
    var textSecondary: UInt32
    /// 強調色（CHANGE_13 §3、CHANGE_14 §2）：只用在按鈕和連結、選取的狀態、建議值（建議主項、建議重量）、
    /// 「下一次」的標記，以及單一數列的圖表（主項進步、體重、有氧、動作詳情的折線）
    var accent: UInt32
    /// accent 上面的文字顏色
    var onAccent: UInt32
    /// 完成的組（整列底色用 18% 透明度，打勾符號用原色）；不拿來表示好壞（CHANGE_13 §3）
    var done: UInt32
    /// 提醒和警示（很久沒練、拉偏少、沒練、簽署快到期、輸入錯誤的提示、安全提示）；不拿來表示好壞（CHANGE_13 §3）。
    /// 每個用到的地方都同時有圖示或文字，不只靠顏色（CHANGE_14 §2）
    var warning: UInt32
    /// 刪除、錯誤
    var danger: UInt32
    /// 部位色：只用在資料圖形和圖例，畫面透過 BodyPart 取用（「增加對比」時換成較亮的版本）
    var lowerBody: UInt32
    var upperBody: UInt32
    /// 可以點的卡片和列按下時的底色（CHANGE_10 §4）：比卡片亮，和輸入框分得開
    var pressed: UInt32

    /// 依 background / card / field / separator / textPrimary / textSecondary / accent / onAccent /
    /// done / warning / danger / lowerBody / upperBody / pressed 的順序
    init(_ hex: [UInt32]) {
        precondition(hex.count == 14)
        (background, card, field, separator, textPrimary, textSecondary) = (hex[0], hex[1], hex[2], hex[3], hex[4], hex[5])
        (accent, onAccent, done, warning, danger) = (hex[6], hex[7], hex[8], hex[9], hex[10])
        (lowerBody, upperBody, pressed) = (hex[11], hex[12], hex[13])
    }

    /// 實體按鈕的唇邊（CHANGE_19 §1）：強調色每個色版乘上 0.62，跟著主題換，不另外寫死色碼
    var accentLip: UInt32 {
        let channels = [(accent >> 16) & 0xFF, (accent >> 8) & 0xFF, accent & 0xFF]
            .map { UInt32((Double($0) * 0.62).rounded()) }
        return channels[0] << 16 | channels[1] << 8 | channels[2]
    }

    /// 系統開關打開時的底色：開關的圓鈕是白色，強調色接近白色時（象牙白）改用較暗的 accentLip 才看得到圓鈕
    var switchOn: UInt32 { Palette.contrastWithWhite(accent) >= 1.5 ? accent : accentLip }

    /// WCAG 2 的對比度（和白色比）
    private static func contrastWithWhite(_ hex: UInt32) -> Double {
        func channel(_ shift: UInt32) -> Double {
            let c = Double((hex >> shift) & 0xFF) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let luminance: Double = 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
        return 1.05 / (luminance + 0.05)
    }

    /// 往白色混 amount（0～1）
    static func lightened(_ hex: UInt32, by amount: Double) -> UInt32 {
        func mixed(_ shift: UInt32) -> UInt32 {
            let value = Double((hex >> shift) & 0xFF)
            let result: Double = value + (255 - value) * amount
            return UInt32(result.rounded()) << shift
        }
        return mixed(16) | mixed(8) | mixed(0)
    }

    /// 亮色的底（例如即時動態按鈕的顏色）配黑字，暗色配白字
    static func isLight(_ hex: UInt32) -> Bool {
        let r = Double((hex >> 16) & 0xFF), g = Double((hex >> 8) & 0xFF), b = Double(hex & 0xFF)
        return (0.299 * r + 0.587 * g + 0.114 * b) / 255 > 0.6
    }

    var tokens: [(name: String, hex: UInt32)] {
        [("background", background), ("card", card), ("field", field), ("separator", separator),
         ("textPrimary", textPrimary), ("textSecondary", textSecondary), ("accent", accent), ("onAccent", onAccent),
         ("done", done), ("warning", warning), ("danger", danger),
         ("lowerBody", lowerBody), ("upperBody", upperBody), ("pressed", pressed), ("accentLip", accentLip),
         ("switchOn", switchOn)]
    }
}

/// 三款主題（CHANGE_23 §4），各有自己的底色、強調色和部位色。App、備份和小工具使用同一份設定。
nonisolated enum AppTheme: String, CaseIterable, Identifiable, Sendable {
    case mist, ivory, ember

    static let defaultTheme: AppTheme = .mist
    static let storageKey = "theme.id"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mist: "霧藍"
        case .ivory: "象牙白"
        case .ember: "暖橘"
        }
    }

    var palette: Palette {
        switch self {
        case .mist:
            Palette([0x09090C, 0x1A1A1D, 0x28282C, 0x2F2F34, 0xF7F7F8, 0xA0A0A6, 0x8C98FF, 0x090B22,
                     0x86DDAE, 0xEFCB7C, 0xF58787, 0x78D6CC, 0xF3A873, 0x38383E])
        case .ivory:
            Palette([0x07070B, 0x1D1D1F, 0x2A2A2D, 0x303034, 0xF7F7F8, 0xA0A0A6, 0xF4F3FA, 0x111114,
                     0x7CE8A4, 0xFFD766, 0xF98080, 0x7296FF, 0xF2A06E, 0x3A3A3F])
        case .ember:
            Palette([0x0D0D0D, 0x191919, 0x272727, 0x2C2C2C, 0xF7F7F8, 0x9C9C9C, 0xFF9130, 0x1E0E00,
                     0x8ADFA6, 0xF3D36B, 0xFF7676, 0x7BE0D3, 0xDCEB72, 0x363636])
        }
    }

    /// 認得的主題 id。舊版的主題換成強調色相近的新主題，不認得時是 nil
    init?(known raw: String) {
        switch raw {
        case "graphiteOrange", "warmSand": self = .ember
        case "graphiteSilver", "pureBlack": self = .ivory
        case "midnightMint", "graphiteBlue", "graphitePurple", "graphitePink", "graphiteCyan",
             "midnightBlue", "coolGray": self = .mist
        default: self.init(rawValue: raw)
        }
    }

    /// 讀存起來的主題 id，沒有或不認得時用預設。小工具讀快照時也用這個，App 還沒開過的舊快照一樣能對應
    init(stored raw: String?) {
        self = raw.flatMap(AppTheme.init(known:)) ?? .defaultTheme
    }

    /// 目前的主題
    static func load(_ defaults: UserDefaults = .standard) -> AppTheme {
        AppTheme(stored: defaults.string(forKey: storageKey))
    }

    /// 啟動時把舊的主題設定換成新的：跟隨系統外觀時用當時選的深色主題，再刪掉不用的設定
    static func migrateLegacySettings(_ defaults: UserDefaults = .standard) {
        let followSystem = "theme.followSystem", dark = "theme.dark", light = "theme.light"
        let stored = defaults.bool(forKey: followSystem)
            ? defaults.string(forKey: dark) ?? "midnightBlue"
            : defaults.string(forKey: storageKey)
        if let stored { defaults.set(AppTheme(stored: stored).rawValue, forKey: storageKey) }
        [followSystem, dark, light].forEach(defaults.removeObject(forKey:))
    }
}

/// 資料圖形專用的部位色（CHANGE_23 §4）：跟著主題換，和操作色分開
nonisolated enum BodyPart: CaseIterable, Sendable {
    case lower, upper

    /// 某個主題的部位色；系統開啟「增加對比」時往白色混 45%，色相不變
    func hex(in palette: Palette, highContrast: Bool = false) -> UInt32 {
        let hex = self == .lower ? palette.lowerBody : palette.upperBody
        return highContrast ? Palette.lightened(hex, by: 0.45) : hex
    }

    var uiColor: UIColor {
        UIColor { traits in
            UIColor(hex: hex(in: AppTheme.load().palette, highContrast: traits.accessibilityContrast == .high))
        }
    }

    var color: Color { Color(uiColor: uiColor) }
}

/// 畫面使用的顏色 token：依目前主題動態決定
enum Theme {
    static let background = token { $0.background }
    static let card = token { $0.card }
    static let field = token { $0.field }
    static let separator = token { $0.separator }
    static let textPrimary = token { $0.textPrimary }
    static let textSecondary = token { $0.textSecondary }
    static let accent = token { $0.accent }
    static let onAccent = token { $0.onAccent }
    static let done = token { $0.done }
    static let warning = token { $0.warning }
    static let danger = token { $0.danger }
    /// 部位色：資料圖形專用（BodyPart）
    static let lowerBody = BodyPart.lower.color
    static let upperBody = BodyPart.upper.color
    static let pressed = token { $0.pressed }
    /// 實體按鈕的唇邊（CHANGE_19 §1）
    static let accentLip = token { $0.accentLip }
    /// 系統開關和滑動按鈕（白字、白圓鈕）的底色（CHANGE_23 §4）
    static let switchOn = token { $0.switchOn }

    /// 卡片的圓角。卡片裡的按鈕和方塊用 Metrics.buttonRadius（內圓角 = 外圓角 − 內距，CHANGE_24 §1）
    static let cardRadius: CGFloat = 32

    /// SwiftUI 在 iPhone 上可能從背景的繪製執行緒取色（例如動畫中），所以取色的 closure 不能綁在主執行緒：
    /// App target 預設是 MainActor，Swift 6 會在執行時檢查，不在主執行緒就閃退。
    /// 每次取色都重新讀主題，換主題後重建畫面就會拿到新顏色
    nonisolated private static func token(_ value: @escaping @Sendable (Palette) -> UInt32) -> Color {
        Color(uiColor: UIColor { _ in UIColor(hex: value(AppTheme.load().palette)) })
    }
}

nonisolated extension Color {
    /// 0xRRGGBB
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }
}

nonisolated extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
