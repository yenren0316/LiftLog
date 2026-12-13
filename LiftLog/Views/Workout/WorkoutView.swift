import SwiftUI
import SwiftData

/// 訓練中畫面（CHANGE_15 §3 起是全高的 sheet），按左上角的收合或往下拖，縮小成分頁列附屬列的「訓練中」橫條
struct WorkoutView: View {
    let session: WorkoutSession

    @Environment(\.modelContext) private var context
    @Environment(WorkoutCoordinator.self) private var coordinator
    @Environment(RestTimer.self) private var restTimer
    @AppStorage(WeightUnit.storageKey) private var unit: WeightUnit = .kg

    @State private var confirmingDiscard = false
    @State private var askingIncomplete = false
    /// 在訓練畫面完成一組、開始休息時打開的休息畫面（CHANGE_20 §4）。從即時動態完成、重開 App 時正在休息都不打開
    @State private var showingRest = false

    private var resting: Bool { showingRest && restTimer.isRunning }

    var body: some View {
        NavigationStack {
            WorkoutEditor(session: session, openAddOnAppear: coordinator.openAddOnExpand,
                          onAutoOpenedAdd: { coordinator.openAddOnExpand = false },
                          onCompleted: {
                              // 打勾之後開始了休息（設定頁沒關掉自動休息、還有下一組）才換成休息畫面
                              if restTimer.isRunning, session.nextSet() != nil { showingRest = true }
                          }) {
                header
            } footer: {
                // 最後一個動作下面的紅字按鈕（CHANGE_10 §0-3，取代右上角的 ••• 選單）
                Button("捨棄訓練", role: .destructive) { confirmingDiscard = true }
                    .font(.headline)
                    .foregroundStyle(Theme.danger)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .safeAreaInset(edge: .top) {
                if !resting { RestTimerBar() }
            }
            // 休息畫面蓋在訓練內容上面（上面的按鈕照舊）；「看訓練內容」、跳過、倒數結束時收起
            .overlay {
                if resting {
                    RestScreen(session: session) { showingRest = false }
                        .transition(.opacity)
                }
            }
            .onChange(of: restTimer.isRunning) { _, running in
                if !running { showingRest = false }
            }
            .animation(.snappy, value: restTimer.isRunning)
            .animation(.snappy, value: resting)
            .sensoryFeedback(.success, trigger: restTimer.finishedCount)
            #if DEBUG
            // 開發用：啟動參數 -demoRest 90 開始休息倒數
            .task {
                let seconds = UserDefaults.standard.integer(forKey: "demoRest")
                if seconds > 0, !restTimer.isRunning { restTimer.start(seconds: seconds) }
                // 開發用：-measureDial YES 先量 2 秒不動時的畫面間隔（對照組，CHANGE_21 §5-3）
                try? await Task.sleep(for: .seconds(0.5))
                await HitchMeter.shared.calibrate()
            }
            #endif
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("縮小", systemImage: "chevron.down") { coordinator.isExpanded = false }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    RestTimerMenu(defaultSeconds: session.orderedItems.last?.restSeconds ?? 90)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成", action: finishTapped)
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.accent)
                        .foregroundStyle(Theme.onAccent)
                }
            }
            .alert("捨棄這次訓練？", isPresented: $confirmingDiscard) {
                Button("取消", role: .cancel) { WorkoutActions.resolveDiscard(.cancel, session: session, in: context) }
                Button("捨棄訓練", role: .destructive) {
                    restTimer.skip()
                    coordinator.isExpanded = false
                    WorkoutActions.resolveDiscard(.discard, session: session, in: context)
                }
            } message: {
                Text("這次訓練的所有組都會刪除，無法復原。")
            }
            .alert("還有沒打勾的組", isPresented: $askingIncomplete) {
                Button("刪除未完成的組", role: .destructive) { finish(.deleteIncomplete) }
                Button("全部標為完成") { finish(.completeAll) }
                Button("取消", role: .cancel) {}
            } message: {
                Text("全部標為完成時，沒填的欄位用灰字的預填值；連預填值都沒有的組會刪除。")
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            SessionTitleField(session: session)
            HStack(spacing: 12) {
                Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                // 經過時間一律用 startedAt 推算
                Label { ElapsedTimeText(since: session.startedAt).accessibilityIdentifier("elapsedTime") } icon: { Image(systemName: "timer") }
            }
            .font(.subheadline)
            .foregroundStyle(Theme.textSecondary)
        }
    }

    private func finishTapped() {
        dismissKeyboard()
        let hasIncomplete = session.items.contains { $0.sets.contains { !$0.isCompleted } }
        if hasIncomplete {
            askingIncomplete = true
        } else {
            finish(.deleteIncomplete)
        }
    }

    private func finish(_ choice: SetLogic.IncompleteChoice) {
        restTimer.skip()
        if WorkoutActions.finish(session, choice: choice, in: context) {
            coordinator.summary = WorkoutSummary(session: session, unit: unit)
        } else {
            coordinator.isExpanded = false
            coordinator.showEmptyFinishNotice = true
        }
    }
}
