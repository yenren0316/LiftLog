#if DEBUG
import Foundation
import QuartzCore
import os

/// 開發用（CHANGE_21 §5-3）：量測拖動重量尺時的卡頓。啟動參數 -measureDial YES 時才量。
/// - 主執行緒每一輪 run loop 的忙碌時間：從醒來（afterWaiting）到這一輪結束、Core Animation 送出畫面之後
///   （beforeWaiting 的最後一個 observer）。一輪超過一個畫面的時間（60 Hz 是 16.7 ms），那一個畫面就來不及畫，
///   算一次卡頓；卡頓時間是超過的部分，比照 Instruments 的 hitch time ratio 用「每秒卡頓幾毫秒」表示。
///   沒有 Simulator.app 的無頭模擬器裡 CADisplayLink 只在畫面有變化時才跳，不能拿來算掉了幾個畫面，所以量主執行緒。
/// - 每經過一格的處理（寫進那一組、存檔）用 os_signpost 的區間記錄（subsystem com.aaronhou.LiftLog、category dial），
///   可以用 Instruments 的 os_signpost 看，也記下最長和平均的時間。
/// 結果寫進系統紀錄（category hitch），用 `log show --predicate 'subsystem == "com.aaronhou.LiftLog"'` 讀
@MainActor
final class HitchMeter {
    static let shared = HitchMeter()

    static let log = Logger(subsystem: "com.aaronhou.LiftLog", category: "hitch")
    static let signposter = OSSignposter(subsystem: "com.aaronhou.LiftLog", category: "dial")
    /// 一個畫面的時間（60 Hz）
    static let frameBudget: CFTimeInterval = 1.0 / 60

    var isEnabled: Bool { UserDefaults.standard.bool(forKey: "measureDial") }

    private var observers: [CFRunLoopObserver] = []
    private var wokeAt: CFTimeInterval?
    private var startedAt: CFTimeInterval = 0
    private var busy: [CFTimeInterval] = []
    private var stepDurations: [CFTimeInterval] = []
    /// 放開（捲動停下來）的那一刻：之前是「捲動中」，之後是「放開後」（寫進那一組、存檔、重算）
    private var releasedAt: (index: Int, time: CFTimeInterval)?
    /// 這次啟動累計（每次拖動結束時寫一行累計）
    private var total = Totals()

    private struct Totals {
        var drags = 0
        var seconds: CFTimeInterval = 0
        var iterations = 0
        var busySeconds: CFTimeInterval = 0
        var hitches = 0
        var hitchSeconds: CFTimeInterval = 0
        var maxBusy: CFTimeInterval = 0
        var steps: [CFTimeInterval] = []
        /// 捲動中（手指按著到慣性停下來）
        var scroll = Window()
        /// 放開後
        var after = Window()
    }

    /// 一段時間裡的忙碌和卡頓
    private struct Window {
        var seconds: CFTimeInterval = 0
        var busySeconds: CFTimeInterval = 0
        var hitches = 0
        var hitchSeconds: CFTimeInterval = 0
        var maxBusy: CFTimeInterval = 0

        mutating func add(_ busy: ArraySlice<CFTimeInterval>, seconds: CFTimeInterval) {
            let over = busy.filter { $0 > HitchMeter.frameBudget }
            self.seconds += seconds
            busySeconds += busy.reduce(0, +)
            hitches += over.count
            hitchSeconds += over.reduce(0) { $0 + $1 - HitchMeter.frameBudget }
            maxBusy = max(maxBusy, busy.max() ?? 0)
        }

        var text: String {
            String(format: "seconds=%.2f busy=%.0fms hitches=%d hitchRatio=%.1fms/s maxBusy=%.1fms",
                   seconds, busySeconds * 1000, hitches, seconds > 0 ? hitchSeconds * 1000 / seconds : 0, maxBusy * 1000)
        }
    }

    var isMeasuring: Bool { !observers.isEmpty }

    /// 開始拖動
    func begin() {
        guard isEnabled, !isMeasuring else { return }
        busy = []
        stepDurations = []
        wokeAt = nil
        releasedAt = nil
        startedAt = CACurrentMediaTime()
        let woke = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.afterWaiting.rawValue, true, Int.min) { _, _ in
            MainActor.assumeIsolated { HitchMeter.shared.wokeAt = CACurrentMediaTime() }
        }
        let sleeping = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, Int.max) { _, _ in
            MainActor.assumeIsolated {
                let meter = HitchMeter.shared
                guard let woke = meter.wokeAt else { return }
                meter.busy.append(CACurrentMediaTime() - woke)
                meter.wokeAt = nil
            }
        }
        for observer in [woke, sleeping].compactMap({ $0 }) {
            CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
            observers.append(observer)
        }
    }

    /// 經過一格的處理：回傳結束時呼叫的 closure（os_signpost 的區間，也記下時間）
    func step() -> () -> Void {
        guard isEnabled else { return {} }
        let state = Self.signposter.beginInterval("dialStep")
        let start = CACurrentMediaTime()
        return {
            Self.signposter.endInterval("dialStep", state)
            HitchMeter.shared.stepDurations.append(CACurrentMediaTime() - start)
        }
    }

    /// 放開了（捲動停下來）：之後的處理算「放開後」
    func released() {
        guard isMeasuring, releasedAt == nil else { return }
        releasedAt = (busy.count, CACurrentMediaTime())
    }

    /// 不拖動時量 seconds 秒（對照組）
    func calibrate(seconds: Double = 2) async {
        guard isEnabled, !isMeasuring else { return }
        begin()
        try? await Task.sleep(for: .seconds(seconds))
        end(label: "idle")
    }

    /// 拖動（含放開後的動畫）結束
    func end(label: String = "dial") {
        guard isMeasuring else { return }
        for observer in observers { CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes) }
        observers = []
        let seconds = CACurrentMediaTime() - startedAt
        let over = busy.filter { $0 > Self.frameBudget }
        let hitchSeconds = over.reduce(0) { $0 + $1 - Self.frameBudget }
        let maxBusy = busy.max() ?? 0
        if label != "dial" {
            let text = String(format: "seconds=%.2f iterations=%d busy=%.1fms hitches=%d hitchRatio=%.1fms/s maxBusy=%.1fms",
                              seconds, busy.count, busy.reduce(0, +) * 1000, over.count,
                              seconds > 0 ? hitchSeconds * 1000 / seconds : 0, maxBusy * 1000)
            Self.log.notice("\(label, privacy: .public) \(text, privacy: .public)")
            return
        }
        total.drags += 1
        total.seconds += seconds
        total.iterations += busy.count
        total.busySeconds += busy.reduce(0, +)
        total.hitches += over.count
        total.hitchSeconds += hitchSeconds
        total.maxBusy = max(total.maxBusy, maxBusy)
        total.steps += stepDurations
        let split = releasedAt ?? (busy.count, CACurrentMediaTime())
        total.scroll.add(busy[..<split.index], seconds: split.time - startedAt)
        total.after.add(busy[split.index...], seconds: CACurrentMediaTime() - split.time)
        let ratio = total.seconds > 0 ? total.hitchSeconds * 1000 / total.seconds : 0
        let stepAvg = total.steps.isEmpty ? 0 : total.steps.reduce(0, +) / Double(total.steps.count) * 1000
        let stepMax = (total.steps.max() ?? 0) * 1000
        let summary = String(format: "drags=%d seconds=%.2f iterations=%d busy=%.0fms hitches=%d hitchRatio=%.1fms/s maxBusy=%.1fms steps=%d stepAvg=%.2fms stepMax=%.2fms",
                             total.drags, total.seconds, total.iterations, total.busySeconds * 1000, total.hitches, ratio,
                             total.maxBusy * 1000, total.steps.count, stepAvg, stepMax)
        Self.log.notice("dial \(summary, privacy: .public)")
        Self.log.notice("dial scroll \(self.total.scroll.text, privacy: .public)")
        Self.log.notice("dial after \(self.total.after.text, privacy: .public)")
    }
}
#endif
