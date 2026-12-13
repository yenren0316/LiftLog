# CHANGE_21 訓練畫面改版：最終報告

- 日期：2026-12-13
- 範圍：`tools/changes/CHANGE_21.md`（原文）。
  - §1 專注模式：進行中的訓練拿掉表格，圓點當導覽，五種組都用面板。
  - §2 面板的大字是白色。
  - §3 「上一次」改成日期；§6 「上次」的格式。兩節共用一個寫法（`LastTime`），一起 commit。
  - §4 休息畫面的進出。
  - §5 每格重量、直接輸入、重量尺。
  - 每一節各自 commit，都是建置成功、全部測試（單元＋UI）通過後才 commit。CLAUDE.md 的執行規則 1～7 照常適用。
    - 資料模型加了兩個選填的欄位（`Exercise.weightStepKg`、`weightStepLbs`），是 SwiftData 的輕量變更，不是資料遷移：沒有改任何現有的資料，所以沒有自動備份、沒有新的 `DataMigrations`（第 2-3 節）。
    - 備份格式升到 version 8（多了這兩個欄位）。
- 結果摘要：
  - 收斂標準全部通過：G1（三種 clean build 0 error、0 warning）、G2（392 個測試都通過）、S1–S6、V1–V8、歷程穩定性四組「全部相同」、空資料。
  - 沒有遇到「先停下來」：1-3 五種組都放進面板；5-3 重量尺捲動中的卡頓 850.0 → 5.3 ms/s，和不動的時候一樣。
  - 沒有觸發規則 3。
  - 截圖檢查找到一個版面問題（寬的數字旁邊單位不見），已經修好（§1 的追加 commit）。
- 驗證環境：Xcode 27.2，iPhone 17 Pro 模擬器（iOS 26.5），測試一律 `-parallel-testing-enabled NO`。最後的全部測試和截圖在乾淨安裝後用 seed＋示範訓練（`-demoData`），空資料（`-emptyData`）放在最後。
- 文件：
  - `tools/changes/CHANGE_21.md`（原文）
  - `SPEC.md`：
    - 開頭摘要。
    - 資料模型（每格重量）。
    - 訓練中畫面：專注模式、目前這組、重量尺、「上一次」「上次」的寫法。
    - 休息計時器：休息畫面的進出。
    - 動作詳情的換算表、DE 建議重量的進位、編輯動作、設定的進位。
    - 備份 version 8、資料庫的輕量變更、開發用參數、已移除。
  - `tools/STATUS.md`
  - `CLAUDE.md`（共用的做法：重量尺、休息畫面的條件、面板和縮起來的動作、「上次」的寫法和每格重量）
  - `tools/CHANGE_20_REPORT.md` 第 14 條（手動開始休息不打開休息畫面）：粗體註記
  - 這份報告

---

## 1. 收斂標準的結果

### 建置與測試
| 標準 | 結果 | 驗證方式 |
|---|---|---|
| G1 | **通過** | 三種 clean build 都是 0 error、0 warning（`grep -c 'warning:'`）：Debug（含測試 target，`build-for-testing`）、Release 模擬器、Release 實機（`CODE_SIGNING_ALLOWED=NO`）。最後的程式（`a074c5c`，含截圖檢查後的版面修正）：Debug 是最後一次全部測試前的 clean `build-for-testing`（新的 derived data），Release 兩種 `clean build`，三種都是 0 error、0 warning。§5 的程式（版面修正前）也跑過一次三種，同樣 0。 |
| G2 | **通過** | 乾淨安裝後跑全部測試：§5 的程式 **392 個全部通過**；最後的程式（加上版面修正）391 個通過，另外 1 個是模擬器漏掉點擊，單獨重跑通過（下表）。單元測試 329（52 檔）＋UI 測試 63（27 檔＋共用）。CHANGE_20 結束時 361 個（單元 310、UI 51）：單元 +19，UI +12（新的 UI 測試檔 `LastTimeUITests`、`PanelColorUITests`、`WeightStepUITests`，`CurrentSetPanelUITests` 和 `RestScreenUITests` 改寫，第 5 節）。 |

每一節 commit 前的全部測試（每一節都在 `git checkout-index` 匯出的、和 commit 內容相同的副本上建置，乾淨安裝後跑）：
| 節 | 全部測試 | 說明 |
|---|---|---|
| §1 | 376 個，375 通過＋1 改測試後通過 | `testEveryKindOfSetUsesThePanel` 沒過（跑步機那一列在畫面外，點到了臥推的圓點）：改測試（明確捲到那一列）後重跑 `CurrentSetPanelUITests` 5 個都通過（第一次的修法還是沒捲到，第 7 節） |
| §2 | 新的 1 個通過 | 只加一個 UI 測試檔 `PanelColorUITests`，App 的程式和 §1 一樣：跑新的測試，其他沿用 §1 的全部測試 |
| §3＋§6 | 384 個，383 通過＋1 重跑通過 | CHANGE_20 版的 `RestScreenUITests` 點「完成第 1 組」沒有反應（截圖時面板還在第 1 組），單獨重跑通過；§4 改寫了這個測試 |
| §4 | 386 個，385 通過＋1 改測試後通過 | `TimerTextUITests.testRestCountdownUpdatesRightAway` 用 `-demoRest` 一啟動就休息，照 §4 先顯示休息畫面，倒數條不在：測試改成先按「看訓練內容」（第 5 節），重跑 TimerTextUITests 3 個都通過。這次跑的時候有兩次啟動各卡了約 17 分鐘（「Setting up automation session」，那時電腦的負載 44），測試本身沒有失敗 |
| §5 | 392 個全部通過 | 乾淨安裝 |
| §1 追加（截圖檢查的版面修正） | 392 個，391 通過＋1 重跑通過 | 最後一次，乾淨安裝、clean build。`PlanSheetUITests.testBackfillUsesThePlanScreen` 點歷程的「更多」選單沒有打開（模擬器漏掉點擊，和這次的改動無關，§5 那次通過），單獨重跑通過。修正前先只跑會截到這三張的 2 個測試（都通過），確認截圖修好了 |

G2 要求的新測試：
| 要求 | 測試 |
|---|---|
| 訓練中畫面沒有組數表格 | `CurrentSetPanelUITests.testThePanelIsTheOnlyInput` |
| 點已完成的圓點 → 面板切到那一組；「更新」改了數值、沒有開始休息；「取消完成」；「刪除這組」確認後刪除 | `CurrentSetPanelUITests.testDotsUpdateUncompleteDeleteAndAdd` |
| 「＋」新增一組，值沿用前一組 | 同上 |
| 點縮起來的動作變成目前的動作，順序不變 | `CurrentSetPanelUITests.testTappingACollapsedRowFocusesItInPlace` |
| 一個動作全部完成後自動切到下一個有沒完成的組的動作，和鎖定畫面的「下一組」一致 | `CurrentSetPanelUITests.testFinishingAnExerciseFollowsTheNextSet`（面板的動作和 `WorkoutSession.nextSet` 一致）、`WorkoutFocusTests`（3 個） |
| 面板能輸入五種組，完成後記錄的值正確 | `CurrentSetPanelUITests.testEveryKindOfSetUsesThePanel`（重量、自重、輔助、負重量、計時、跑步機，點回那個動作看圓點記下的值）、`SetPanelTests`（5 個） |
| 「上一次」的日期：今天、昨天、同一年、不同年；用哪一筆紀錄的規則不變 | `LastTimeTests.dayIsTodayYesterdayOrADate`、`WorkoutActionsTests` 的上一次（同角色優先，`previousDate`）、`LastTimeUITests`（2 個：面板和接下來、編輯過去的訓練的表格） |
| 休息中縮小再打開顯示休息畫面；點「下一組」卡片切到內容；點倒數條回到休息畫面；休息結束或跳過切到內容、面板停在下一組 | `RestScreenUITests.testReopeningDuringRestShowsTheRestScreen`、`testRestScreenAndBarShareTheCountdown`、`testRestEndingShowsTheNextSet`；即時動態完成後打開 App：`LiveActivityUITests` |
| 休息畫面和倒數條的 −15、+15、跳過同步 | `RestScreenUITests.testRestScreenAndBarShareTheCountdown`、`TimerTextUITests.testRestCountdownUpdatesRightAway` |
| 每格重量：預設值和現在的進位相同；改了之後重量尺、−／＋、DE 建議重量、強度換算表都跟著改；包含在備份裡 | `WeightStepTests`（4 個）、`WeightStepUITests.testWeightStepFromTheCardMenu`、`BackupTests`（version 8） |
| 直接輸入 31.8 原樣記錄 | `WeightStepUITests.testDirectInputKeepsAnOffGridValue`、`SetPanelTests.directInputKeepsTheValue` |
| 「上次」的格式：有重量、重量是 0、計時、跑步機、輔助型 | `LastTimeTests.lineWithLastPrefix`、`representativeSet`、`slotAdviceUsesTheSameFormat`、`LastTimeUITests` |
| （5-3）重量尺 | `WeightDialTests`（3 個）、`DialDragUITests.testDraggingTheRulerBackAndForth`（來回拖、量測） |
| （5-3）只改值的存檔不重算 | `WorkoutActionsTests.draftValueSavesAreMarkedForTheSaveObservers` |

### 程式碼檢查
| 標準 | 結果 | 怎麼查、查到什麼 |
|---|---|---|
| S1 | **通過** | `grep 'func nextSet\|func currentSet'`：只有 `WorkoutSession.nextSet(in:)`（`Logic/ExerciseHistory.swift`）和它用的 `SetLogic.nextSet`（`currentSet` 改名）。呼叫的地方：`WorkoutFocus`（訓練畫面的目前動作）、`WorkoutEditor`、`WorkoutService`（要不要開始休息）、`LiveActivityController`（鎖定畫面、動態島）。`Shared/WorkoutActivityViews.swift` 的 `nextSet(recordable:)` 是畫面的一段，不是計算 |
| S2 | **通過** | 完成一組只有 `WorkoutService.complete`（裡面呼叫 `WorkoutActions.complete` 寫入）。面板的「完成第 N 組」、圓點的「完成第 N 組」、編輯過去的訓練的 ✓、即時動態的「完成這組」都呼叫它；`completeFilledSets` 是結束訓練時把填了值的組補打勾，不是完成一組 |
| S3 | **通過** | `SetRow(` 只在 `WorkoutEditor.exerciseSection`，而 `exerciseSection` 只在 `session.isActive == false`（編輯過去的訓練）時用；進行中的訓練畫 `CurrentSetPanel` 和 `CollapsedExerciseRow` |
| S4 | **通過** | 每格重量只從 `RoundingSteps.step(equipment:unit:custom:)` 來（`Exercise.weightStep(unit:)`、`PlanExercise.weightStep(unit:)`）。`grep '\b2\.5\b'` 剩下的：設定頁進位的 stepper 每格 2.5 lb（設定本身）、圖表的邊距、圓點和獎盃的線寬、padding，都不是重量的格子 |
| S5 | **通過** | 「上次」「上一次」的值只從 `LastTime` 來（`value`、`day`、`text`、`line`）。`grep '上次\|上一次'` 剩下的：小工具和詳情的「上次訓練」「N 天前」（不是那一組的值，第 6 節第 15 條）、跑步機的「沿用上次」、建立菜單的「上次是…拉」「輪替的下一個（上次：深蹲）」、訓練狀態的「主項：上次 深蹲 → 下次 …」（動作名稱）、「上一次」欄的標題文字 |
| S6 | **通過** | 腳本列出全部 `UserDefaults.standard.<bool\|string\|integer\|double\|object>(forKey: "字面值")`，檢查都在 `#if DEBUG` 裡：outside 0。新的 `-demoWorkoutNames`、`-measureDial` 列進 SPEC 第 13 節 |

### 畫面驗證
| 標準 | 結果 | 截圖 |
|---|---|---|
| V1 訓練中畫面：目前動作的面板＋縮起來的動作 | **通過** | `V1_workout_focus.png`（臥推的面板，輔助引體向上、跑步機縮成一列：「5 組・上次 -19 kg × 5・9/17」「上次 15 分鐘・昨天」）；`V1_focus_pull.png`（點縮起來的輔助引體向上：在原位展開成面板，臥推縮成一列留在上面、跑步機在下面，順序不變）；`V1_auto_switch.png`（先做完跑步機、再做完臥推 3 組，自動切到輔助引體向上，和鎖定畫面的下一組一樣；跑步機那一列的圓點是完成的 done 色） |
| V2 點已完成的圓點 | **通過** | `V2_done_set.png`（「第 1 組・已完成」、勾勾的圓點有強調色外框、「更新第 1 組」「取消完成」「刪除這組」）；`V2_delete_confirm.png`（置中的「刪除第 3 組？」，有「取消」） |
| V3 計時型和跑步機的面板 | **通過** | `V3_kind_timed.png`（棒式：大字「50 秒」、秒數的尺、負重）；`V3_kind_treadmill.png`（跑步機：「16 分鐘」、坡度、速度）；另外四種：`V3_kind_weight.png`（57.5 kg）、`V3_kind_bodyweight.png`（反式划船：6 下、負重）、`V3_kind_assisted.png`（雙槓撐：13 輔助 kg）、`V3_kind_negative.png`（輔助引體向上：-18 kg） |
| V4 面板的大字是白色（預填的也是） | **通過** | `V4_panel_white_numbers.png`（預填的 55 kg、8 下都是主要文字色；`PanelColorUITests` 量了像素） |
| V5 編輯過去的訓練：表格還在、「上一次」是日期 | **通過** | `V5_past_table_dates.png`（「編輯訓練」的表格，「上一次」欄「50 × 5・1/10」） |
| V6 休息畫面，從訓練內容點倒數條回到休息畫面 | **通過** | `V6_rest_screen.png`（休息畫面）→ `V6_content_with_bar.png`（看訓練內容：倒數條 1:17，面板在第 2 組）→ `V6_back_to_rest.png`（點倒數條回到休息畫面，1:15，同一個倒數）；`V6_reopen_rest.png`（縮小再打開先顯示休息畫面） |
| V7 ⋯ 選單的「每格重量」、每格 1 kg 的尺 | **通過** | `V7_weight_step_menu.png`（「每格重量 2.5 kg」的子選單：0.5、1、1.25、2、2.5、5 kg、「自訂每格重量…」）；`V7_ruler_1kg.png`（選 1 kg 之後，前蹲舉的尺每格 1 kg、長刻度每 5 kg，＋ 一次 1 kg）；另外 `V7_direct_input_31.8.png`（直接輸入 31.8，完成鈕「31.8 kg × 8」）、`V7_ruler_after_drags.png`（量測時來回拖 6 次之後） |
| V8 「接下來」顯示「上次 8 下」的樣子 | **通過** | `V8_up_next_reps.png`（「接下來 腹肌滾輪 3 組・上次 10 下・12/10」，縮起來的列也一樣；自重的動作沒有重量時寫次數） |
| 歷程穩定性（每輪重跑） | **通過** | 紀錄、統計、動作庫第 1 層、分類清單（核心）各 0.5 秒連拍 5 張，`swift tools/pixel_compare.swift --mask-top 200` 都「全部相同」（`stability_pixel_compare.txt`）。分類清單的最後一列在分頁列後面，是 CHANGE_11 就有的 DEBUG 問題（第 7 節） |
| 空資料 | **通過** | `E_today.png`（「主項」下面是「—」、「2 個動作」、本週 0 天）、`E_plan.png`（兩格都是「沒有符合的動作，這一格會略過」） |

截圖逐張看過：
- 第一次截圖（§5 的全部測試）裡，`V3_kind_weight.png`「57.5」和 `V7_direct_input_31.8.png`「31.8」後面的「kg」不見了，「上一次」掉到大字下面；`V3_kind_assisted.png` 的「輔助 kg」斷成兩行。
- 原因：數字欄是固定寬度，數字寬的時候單位的文字被擠壓；外層用最後一行的基線對齊，「上一次」跟著往下。
- 修法：單位固定一行、不壓縮，空間不夠時縮「上一次」（最小一半）。沒有用 ViewThatFits 換版面：打字時數字變寬會換版面、輸入框重建、鍵盤收起來。
- 修好後的三張是最後一次全部測試的截圖。其他沒有截斷、重疊，顏色都是主題 token，首頁一個畫面放得下（`TodayLayoutUITests`）。

---

## 2. 規格要求查的原因

### 2-1. 1-3：面板原本支援哪些種類、這次補了哪些
- CHANGE_19～20 的「目前這組」只在 **重量型（weight）和輔助型（assisted）** 出現：大字重量、轉盤、次數的 −／＋。
  - 負重量（輔助引體向上這種記成負數的重量型）在轉盤上可以走到 −200，但鍵盤要在表格輸入。
  - 自重、計時、跑步機沒有面板，只能用表格。
- 這次補上（`SetPanel.layout`，全部用同一個面板，一個主要的值配重量尺，其他的值一列 −／＋）：
  | 種類 | 以前 | 這次 |
  |---|---|---|
  | 重量型 | 重量、次數 | 照舊；每格是動作的每格重量；數字可以直接輸入 |
  | 負重量（輔助引體向上） | 重量（轉盤可以到負數）、次數 | 照舊；直接輸入用有負號的鍵盤 |
  | 輔助型（雙槓撐） | 輔助重量、次數 | 照舊（單位寫「輔助 kg」） |
  | 自重（反式划船） | 沒有 | **次數（大字和尺，一格 1 下）、負重（選填）** |
  | 計時（棒式） | 沒有 | **秒數（一格 5 秒，長刻度每 30 秒）、負重** |
  | 跑步機 | 沒有 | **分鐘（一格 1 分鐘）、坡度（0.5）、速度（0.1）** |
- 每一種完成後記下的值都對：`CurrentSetPanelUITests.testEveryKindOfSetUsesThePanel`（六個動作各調一格再完成，點已完成的第 1 組，面板上的值就是調過的值）、`SetPanelTests`（每一種的欄位、範圍、一格、寫回 `SetValues`）。

### 2-2. 5-3：重量尺卡頓的原因，修改前後的量測
- 怎麼量：
  - 加了 DEBUG 的量測工具 `HitchMeter`（啟動參數 `-measureDial YES`）。它記主執行緒每一輪 run loop 忙了多久：超過一個畫面（16.7 ms）就算一次卡頓，hitchRatio 是每秒卡頓幾毫秒，和 Instruments 的 hitch time ratio 同一個定義。每經過一格的處理用 os_signpost 記。
  - 無頭模擬器的 CADisplayLink 只在畫面有變化時才跳，不能拿來算掉了幾個畫面，所以量主執行緒。
  - `DialDragUITests` 來回拖 6 次（每次約 140 pt、0.7 秒），結果寫進系統紀錄。
  - 修改前和修改後用同一套計時，分成「捲動中」（手指按著到慣性停下來）和「放開後」（放開後 1 秒）。修改前是 §1 的程式（CHANGE_20 的轉盤），加上同樣的標記，只在暫存的副本裡量。
- 原因：
  - 轉盤每過一格就把值寫進那一組，然後存檔。每次存檔，整個訓練畫面的清單都重算（每個動作的上一次、預填、建議，每一段 6～12 ms）。
  - 存檔通知也觸發統計（`StatsCache`，約 340 ms）、小工具快照（`SnapshotWriter`，約 320 ms）和即時動態的重算，都在主執行緒。
  - 拖動的時候主執行緒有 90% 的時間在忙。原始紀錄和暫時計時的分項在 `tools/screens/change21/dial_measure_before.txt`。
- 做法：
  1. 照原文改成系統的橫向 `ScrollView`：`scrollTargetBehavior(.viewAligned)`、`scrollPosition(id:anchor:)`、`.sensoryFeedback(.selection)`（`WeightRuler`）。
     - 捲動中只更新尺和面板的大字。
     - 停下來（`onScrollPhaseChange` 變成 idle）才寫進那一組，只存一次檔。
  2. 這樣還是每次放開都觸發一次統計和小工具快照的重算，放開後主執行緒會卡住約 0.6 秒。
     - 兩者都只看已結束的訓練和完成的組，所以改進行中訓練裡還沒完成的組的值，結果不會變。
     - 改成這種存檔不重算：`WorkoutActions.update` 存檔時標出 `isSavingDraftValues`，存檔通知看到就跳過。即時動態照樣更新，因為它顯示下一組的值。
     - −／＋ 和直接輸入也走這條路，一起受益。
     - 通知在 `save()` 裡同步送出，`WorkoutActionsTests.draftValueSavesAreMarkedForTheSaveObservers` 驗證了這一點。
- 結果（Debug 版、iPhone 17 Pro 模擬器；原始紀錄在 `tools/screens/change21/dial_measure_after.txt`）：
  | | 修改前 | ScrollView | ScrollView＋不重算 |
  |---|---|---|---|
  | 捲動中 hitchRatio | 850.0 ms/s | 5.7 ms/s | **5.3 ms/s** |
  | 捲動中卡頓次數／最長的一輪 | 14 次／881.9 ms | 2 次／52.5 ms | **2 次／47.9 ms** |
  | 捲動中主執行緒忙碌的比例 | 90% | 15% | **15%** |
  | 每一格的處理（平均／最長） | 12.31／42.05 ms | 0.01／0.02 ms | **0.01／0.02 ms** |
  | 放開後 hitchRatio | 589.9 ms/s | 713.5 ms/s | **182.1 ms/s** |
  | 放開後最長的一輪 | 614.0 ms | 642.2 ms | **250.6 ms** |
  - 不動的對照組是 0～5.9 ms/s，捲動中已經和不動的時候一樣。剩下的 2 次卡頓都在第一次拖動（第一次排版）。
  - 放開後還有一段約 250 ms 的忙碌。暫時的計時（量完拿掉）：
    - 存檔 1.5～2 ms。
    - 清單重算約 5 次，每次約 17 ms（目前的動作 10 ms、縮起來的列 3～4 ms）。
    - 即時動態同步在主執行緒上約 7 ms。
    - 其他是 SwiftUI 的排版和繪製，不在 App 的程式裡。
  - 這是 Debug 版模擬器的數字，實機 Release 版要用手感確認（第 8 節）。
- 判斷：**捲動中已經順了，沒有「先停下來」**。放開後的那一段寫進實機確認清單；如果實機上停下來那一下感覺得到，下一輪再處理清單重算的次數。

### 2-3. 每格重量的欄位不是資料遷移
- `Exercise` 多了兩個選填的欄位 `weightStepKg`、`weightStepLbs`，預設 nil（跟著設定頁的進位）。SwiftData 開檔時自己加欄位（輕量變更），不改任何一筆現有的資料，所以不是 CLAUDE.md 規則 6 說的資料遷移：沒有自動備份、沒有新的 `DataMigrations`、沒有「只執行一次」的標記。
- 備份 JSON 升到 version 8，多了這兩個欄位（選填）。v7 以前的檔案沒有這兩個欄位，匯入後是 nil，和沒設過一樣，不用重跑遷移（規則 7 的遷移清單不變）。
- 驗證（模擬器，覆蓋安裝，`simctl install` 不先刪除）：
  1. 乾淨安裝 §4 的版本（還沒有這兩個欄位），用 `-demoData` 載入 seed＋示範訓練。
  2. 用 sqlite3 讀資料庫：ZBODYWEIGHT 23、ZEXERCISE 68、ZSESSIONEXERCISE 591、ZSETRECORD 1880、ZWORKOUTSESSION 256 筆；ZEXERCISE 沒有 ZWEIGHTSTEP 欄位。
  3. 覆蓋安裝 §5 的版本，不帶任何參數啟動。
  4. 五個資料表的筆數都一樣；ZEXERCISE 多了 `ZWEIGHTSTEPKG`、`ZWEIGHTSTEPLBS`，68 筆都是 nil（跟著設定頁）。
  5. `Documents/AutoBackups` 只有舊版第一次啟動時現有的兩個遷移寫的備份（20:45:04、05），新版啟動後沒有新的備份，也沒有跑任何遷移。

---

## 3. 「先停下來」的情況
- **沒有**。
  - 1-3：五種組都放得進面板（第 2-1 節），沒有保留表格的種類。
  - 5-3：照原文改成系統的捲動視圖之後，捲動中的卡頓和不動的時候一樣（第 2-2 節），不是「還是不順」。放開之後那一段（模擬器 Debug 版約 250 ms）寫進實機確認清單。

---

## 4. 刪掉的程式
- 進行中訓練的每一組表格：`WorkoutEditor` 在進行中的訓練不再畫 `SetRow`（表格只在編輯過去的訓練，`exerciseSection`）；表格的元件本身留著給編輯過去的訓練用。
- `WeightDialView`（CHANGE_19～20 的重量轉盤）、`HorizontalDragGesture`、`HorizontalPanRecognizer`（CHANGE_20 §3 的 UIKit pan）和 `import UIKit.UIGestureRecognizerSubclass`：換成系統的橫向 `ScrollView`（`WeightRuler`）。
- `WeightDial.steps(translation:)`、`WeightDial.ticks(around:step:count:range:major:)`、`WeightDial.reps(_:by:)`：拖曳的位移換格子、自己畫的刻度、次數的範圍，換成捲動位置換格子（`index(offset:)`）、`indices`、`isMajor`，次數在 `SetPanel`。
- `SetFormat.short`（「上一次」欄的短格式）：換成 `LastTime.value`。
- `Role.shortTitle` 和 `SetHint.previousRole`、`SetRowInfo.previousRole`：「上一次」後面改成日期，角色的簡稱沒有地方用了。
- `WorkoutSession.currentSet`、`SetLogic.currentSet`：改名 `nextSet`（同一個函式，名稱對齊「下一組」）。
- `WorkoutEditor.onCompleted` 和 `WorkoutView.showingRest`：休息畫面改成只看 `RestTimer.isRunning` 和 `WorkoutCoordinator.restScreenHidden`。
- 測試：`WeightDialTests` 的 `dragDistanceBecomesSteps`、`ticksAroundTheValue`、`repsStayBetweenOneAndNinetyNine`（換成 `scrollOffsetBecomesTheCenteredTick`、`majorTicks`，次數在 `SetPanelTests`）；UI 測試裡在表格輸入、打勾的步驟都改成用面板（第 5 節）。

---

## 5. 改寫的舊測試
- `CurrentSetPanelUITests`（CHANGE_19～20 的表格加面板）整個改寫成 5 個，對應 G2 的新測試：
  - 訓練中沒有表格、面板是唯一的輸入。
  - 圓點的更新、取消完成、刪除、＋。
  - 點縮起來的動作在原位展開。
  - 做完一個動作自動切到下一組。
  - 五種組。
- `RestScreenUITests`（CHANGE_20 的三步）改寫成 3 個，照 §4 的規則：
  - 休息畫面和倒數條同步，點倒數條回去，點「下一組」卡片切到內容。
  - 縮小再打開先顯示休息畫面。
  - 休息結束回到下一組。
- `LiveActivityUITests`：從即時動態完成之後打開 App，CHANGE_20 是「倒數在最上面」，改成先看到休息畫面，點「下一組」卡片後面板的圓點是第 1 組完成、第 2 組是下一組（以前看表格的打勾）。
- `KeyboardUITests` 兩個（訓練畫面的欄位、點空白處）、`NewRecordUITests`：在表格輸入改成在面板輸入。
- `TimerTextUITests.testRestCountdownUpdatesRightAway`：`-demoRest` 一啟動就休息，照 §4 先顯示休息畫面；改成先按「看訓練內容」，再測倒數條的 +15、−15、跳過。
- 單元測試：
  - `WeightDialTests`：刪掉拖曳位移、自己畫的刻度、次數範圍三個，換成捲動位置和長刻度兩個。
  - `WorkoutActionsTests`：`previousRole` 換成 `previousDate`，拿掉 `Role.shortTitle` 的檢查。
  - `FamiliarizationTests`：一行摘要後面多了日期。
  - `LogTypeAndUnitTests`：`SetFormat.short` 換成 `LastTime.value`。
  - `BackupTests`：備份版本 7 → 8。
  - `WorkoutServiceTests`：改名 `nextSetCrossesExercises`。
- §4 讓 §1 的 `testEveryKindOfSetUsesThePanel` 要多一步：跳過休息後面板回到順序上的下一組（臥推第 2 組，也順便檢查這一點），再點回那個動作看記下的值。

---

## 6. 自行決定的事項

### §1 專注模式
1. 「下一組」只有 `WorkoutSession.nextSet`（S1，CHANGE_16 的 `currentSet` 改名）：面板沒點圓點時的那一組、目前的動作（沒點過時）、休息畫面和即時動態的「下一組」都用它，所以自動切換的結果和鎖定畫面一樣（`WorkoutServiceTests.focusFollowsTheSameNextSetAsTheLiveActivity`）。
2. 目前的動作存在 `WorkoutCoordinator`（`focusedItemID`、`selectedSetID`），縮小再打開訓練畫面時照舊。規則在 `WorkoutFocus`（純邏輯、有單元測試）：
   - 沒點過：下一組所在的動作；全部完成時：最後完成一組的動作。
   - 點過的動作做完、而且還有下一組：回到跟著下一組（自動切換）。點過的動作本來就做完了（例如點了已經完成的動作去看）不切走。
   - 換到別的動作時面板回到它的下一組、改到一半的值丟掉，清單捲到它。
3. 已完成的組：面板改的值先留在畫面上，按「更新第 N 組」才寫進去（只改數字，不改完成時間、不開始休息、不震）；點別的圓點或動作就丟掉。還沒做的組：改的值照舊直接寫進那一組（和以前在表格輸入一樣，即時動態跟著顯示）。
4. 「刪除這組」也給還沒做的組（多做的組不想做時要能刪）；刪除一律用置中的 alert 確認，有「取消」。
5. 組的種類（正式、熱身、MAX）以前在表格的組號上改，表格拿掉後放進 ⋯ 選單的「第 N 組是」（面板現在這一組）。
6. 「＋」新增的組沿用前一組的值（有輸入用輸入的，沒有用灰字預填），種類是正式組，寫進那一組，所以面板和即時動態一樣顯示它。
7. 縮起來的動作用 `TapListRow`（整列可點、按壓色）；右邊的小圓點只表示完成了沒有（done 色和中性色，VoiceOver 念「名稱，角色，5 組・上次 25 kg」）。
8. 目前的動作的 ⋯ 選單和以前一樣；縮起來的動作沒有 ⋯（先點它變成目前的動作）。

9. 截圖檢查後加的：面板的單位（kg、秒、輔助 kg）固定一行、不壓縮，空間不夠時縮「上一次」（最小一半）；不用 ViewThatFits 換版面（打字時數字變寬會換版面、輸入框重建、鍵盤收起來）。
### §2 白色的大字
10. 面板只有「完成第 N 組」會記錄的值，所以預填的值也用主要文字色（輸入框的提示文字也是）；編輯過去的訓練的表格照舊灰字預填（那裡灰字表示「沒有輸入，會沿用」）。§2 的程式和 §1 的面板一起寫好，§2 的 commit 是驗證它的像素測試。

### §3、§6 上一次、上次
11. 寫法只有 `LastTime`（S5）：`value`（值）、`day`（日期）、`text`（兩個放在一起）、`representative`（一行摘要用哪一組）。兩節共用，一起 commit。
12. 日期用日曆日：今天、昨天，其他同一年「11/30」、不同年「2025/11/30」。
13. 一行摘要（接下來、縮起來的動作、處方說明、建立菜單、「下一次」卡）有重量時只寫重量（原文「上次 25 kg」）；負重量、輔助型、自重和計時的負重都帶次數或秒數（「上次 -20 kg × 5」「上次 輔助 19 kg × 5」「上次 +10 kg × 12」「上次 +24 kg × 60 秒」），只寫重量看不出是負重還是輔助。
14. 一行摘要的代表組：最重的一組（同重量次數多的）；沒有重量時次數最多的、計時最久的、跑步機最後一組；不含熱身。以前是「最重的重量」，重量都是 0 時寫「上次 0 kg」，這次改成「上次 8 下」。
15. 動作詳情的「上次 N 天前」和小工具的「上次訓練」不是「上一次」的那筆紀錄，不在範圍內，沒有改。

### §4 休息畫面
16. 休息畫面顯示的條件是「休息中而且使用者沒有切到訓練內容」（`restScreenHidden`，存在 `WorkoutCoordinator`）。變回 false 的時機：打開訓練畫面（訓練中橫條、即時動態、往下拖縮小後再打開）、開始新的休息、回到前景、深層連結、點倒數條。
17. 所以手動開始的休息也先顯示休息畫面（**推翻 CHANGE_20 第 14 條**「從計時器按鈕手動開始不打開」，舊報告加了註記）：原文「休息中訓練畫面每次出現都先顯示休息畫面」。
18. 休息結束或跳過時只有「休息畫面開著」才把面板帶回下一組；已經在看訓練內容（例如正在改別的動作）時不動，避免倒數結束把畫面拉走。
19. 「下一組」卡片整張是按鈕（`.tapCard`，按壓色），和「看訓練內容」做一樣的事。
20. 「面板停在下一組」的「下一組」是全 App 同一個（依順序第一個沒打勾的組，和休息畫面的「下一組」卡片、鎖定畫面一樣）：休息前自己點了別的動作（例如臥推的架子被占走先做引體向上），休息結束或跳過後面板回到順序上的下一組，要再點一次那個動作。這樣休息畫面寫的「下一組」和回到訓練內容看到的一致（原文「面板停在下一組」）；會不會太常要點回去，列在實機確認清單。

### §5 每格重量、直接輸入、重量尺
21. 每格重量存在動作上，kg 和 lbs 分開（換單位時各自的值，不用換算出 0.4536 這種格子）；nil 表示跟著設定頁的進位，選回和設定一樣的值時存 nil，所以設定頁改了進位，沒有自己設的動作跟著改。
22. 選項照原文：kg 0.5、1、1.25、2、2.5、5，lbs 1、2.5、5、10，加上「自訂…」（置中的輸入框，大於 0、不超過 100）。跑步機沒有重量，沒有這個選項。
23. 每格重量的來源只有 `RoundingSteps.step(equipment:unit:custom:)`（S4），經過 `Exercise.weightStep(unit:)`、`PlanExercise.weightStep(unit:)`：重量尺、−／＋、DE 建議重量、強度換算表都用它。
24. 直接輸入的值原樣存（31.8 就是 31.8）；顯示的小數位：kg 到 0.1，lbs 到 0.5（換算回 kg 存）。之後按 −／＋ 或捲重量尺時，第一格走到那個方向最近的格子（31.8 每格 2.5：＋ 是 32.5、− 是 30）。碰一下重量尺沒有捲到別的格子時不改值。
25. 重量尺捲動中只更新尺和大字，停下來（`onScrollPhaseChange` 變成 idle）才寫進那一組、存一次檔（第 2-2 節）。從開始捲動的那一格算起，走到下一格就有第一下觸覺；碰一下沒有走到別的格子不改值。
26. 改進行中訓練裡還沒完成的組的值（重量尺、−／＋、直接輸入）時，存檔後不重算統計和小工具快照（`WorkoutActions.isSavingDraftValues`）：兩者只看已結束的訓練和完成的組，結果不會變；完成一組、更新已完成的組、取消完成、刪除照舊重算。即時動態照樣更新。原文 5-3 要找出卡頓的原因，這是量出來的第二個原因（第 2-2 節）。
27. 秒數、分鐘、坡度、速度的一格和範圍是固定的（秒 5、分鐘 1、坡度 0.5、速度 0.1），不跟每格重量。

### 其他
28. 示範的計時動作「棒式」只在 `-demoWorkoutNames` 用到時建立（截圖和五種組的 UI 測試用），平常的示範資料不變。

---

## 7. 未解決的事項
- 沒有功能上未解決的。**沒有觸發規則 3**：
  - `testEveryKindOfSetUsesThePanel` 失敗了三次，每次是不同的原因（都是測試的問題，App 沒有改）：
    - 第一次：模擬器漏掉「＋」的點擊，改成沒變時再按一次。
    - 第二次：跑步機那一列在畫面外、清單是 lazy 的，那一列不存在（第一次的修法沒捲到，第二次明確捲到它）。
    - 第三次：§4 之後跳過休息回到順序上的下一組。
  - 同一個原因最多修 2 次。
- 重量尺放開之後，模擬器 Debug 版還有約 250 ms 的忙碌（清單重算約 5 次加上 SwiftUI 的重畫，第 2-2 節）：看實機的手感，下一輪再決定要不要減少清單重算的次數。
- CHANGE_11 留下的兩個 DEBUG 小問題照舊：
  - `-emptyData` 之後再用 `-demoData`，動作沒有輪替順序。這次第一次全部測試的 `PlanRulesUITests`、`PlanSheetUITests`、`RotationRingUITests` 因為這個失敗，乾淨安裝後通過。
  - `-scrollToBottom 分類` 的最後一列在分頁列後面。

---

## 8. 實機確認清單
1. **重量尺**：左右捲動順不順、停下來對齊格子的感覺、每一格的觸覺；從尺上開始上下滑，清單要能捲動；**放開之後那一下會不會頓一下**（模擬器 Debug 版還有約 250 ms，第 2-2 節）。
2. **圓點**：點已完成的圓點切過去、「更新第 N 組」「取消完成」「刪除這組」，回到下一組的手感；「＋」新增一組。
3. **專注模式**：縮起來的動作點了在原位展開、捲到它；一個動作做完自動切到下一個動作，**會不會太突然**。
4. **休息畫面**：
   - 完成一組、從動態島或鎖定畫面完成、縮小再打開、回到 App，都先看到休息畫面。
   - 自己點了別的動作再休息，休息結束後面板回到順序上的下一組：會不會太常要點回去。
   - 「看訓練內容」或點「下一組」卡片切過去；點上面的倒數條回來；來回切換的手感。
   - 倒數結束或跳過時回到訓練內容、面板在下一組（有震動）。
5. **直接輸入**：點大字或次數直接打數字；31.8 這種值記下來不變。
6. **每格重量**：⋯ 選單的「每格重量」選 1 kg 後尺和 ＋ 一次 1 kg；「自訂…」；編輯動作裡的同一個選擇。
7. **上一次、上次**：日期好不好讀；自重的動作「上次 8 下」。
8. **白色的大字**：預填的值也是白色，會不會分不出自己有沒有改過。
9. **很寬的重量**（例如 102.5 kg）：單位跟在數字旁邊，「上一次」縮小後還讀得清楚嗎。

---

## 9. 截圖索引（`tools/screens/change21/`）
都是乾淨安裝＋`-demoData`（seed＋示範訓練）。V 開頭的是 UI 測試的截圖（`XCTAttachment`，用 `xcresulttool export attachments` 取出）；V3 的重量、輔助型和 V7 的直接輸入是版面修正後最後一次全部測試的，其他是 §5 的全部測試的。空資料最後截。

| 檔名 | 內容 | 標準 |
|---|---|---|
| `V1_workout_focus.png` | 訓練中：臥推的面板，其他動作縮成一列 | V1 |
| `V1_focus_pull.png` | 點縮起來的輔助引體向上，在原位展開 | V1 |
| `V1_auto_switch.png` | 臥推做完自動切到輔助引體向上 | V1 |
| `V2_done_set.png` | 已完成的第 1 組：更新、取消完成、刪除這組 | V2 |
| `V2_delete_confirm.png` | 「刪除第 3 組？」的置中確認 | V2 |
| `V3_kind_timed.png` | 計時（棒式）的面板 | V3 |
| `V3_kind_treadmill.png` | 跑步機的面板 | V3 |
| `V3_kind_weight.png`、`V3_kind_bodyweight.png`、`V3_kind_assisted.png`、`V3_kind_negative.png` | 重量、自重、輔助型、負重量的面板 | V3（1-3 的五種組） |
| `V4_panel_white_numbers.png` | 預填的大字也是白色 | V4 |
| `V5_past_table_dates.png` | 編輯過去的訓練：表格、「上一次」的日期 | V5 |
| `V6_rest_screen.png` | 休息畫面 | V6 |
| `V6_content_with_bar.png` | 看訓練內容：倒數條、面板在下一組 | V6 |
| `V6_back_to_rest.png` | 點倒數條回到休息畫面 | V6 |
| `V6_reopen_rest.png` | 縮小再打開，先顯示休息畫面 | V6 |
| `V7_weight_step_menu.png` | ⋯ 選單的「每格重量」 | V7 |
| `V7_ruler_1kg.png` | 每格 1 kg 的重量尺 | V7 |
| `V7_direct_input_31.8.png` | 直接輸入 31.8 | 5-2 |
| `V7_ruler_after_drags.png` | 量測時來回拖 6 次之後的重量尺 | 5-3 |
| `V8_up_next_reps.png` | 「接下來」「上次 10 下」 | V8 |
| `stability_records_1～5.png`、`stability_stats_1～5.png`、`stability_library_1～5.png`、`stability_category_1～5.png` | 歷程穩定性的連拍（紀錄、統計、動作庫、分類清單） | 歷程穩定性 |
| `stability_pixel_compare.txt` | 連拍的比對結果（都「全部相同」） | 歷程穩定性 |
| `E_today.png`、`E_plan.png` | 空資料的今天、建立菜單 | 空資料 |
| `dial_measure_before.txt`、`dial_measure_after.txt` | 重量尺修改前、修改後的量測紀錄 | 5-3 |

---

## 10. commit 列表
| commit | 內容 |
|---|---|
| `8abc85e` | CHANGE_21 §0: save the request |
| `71a660c` | CHANGE_21 §1: focus mode, one panel for every kind of set, dots as navigation |
| `05099d2` | CHANGE_21 §2: verify the panel's numbers are always the primary text color |
| `60f413b` | CHANGE_21 §3 §6: dates after 上一次 and one formatter for 上次 |
| `4c04fb6` | CHANGE_21 §4: show the rest screen whenever the workout opens during rest |
| `952f73d` | CHANGE_21 §5: per-exercise weight step, exact direct input, a scroll-view ruler |
| `a074c5c` | CHANGE_21 §1: keep the panel's unit on one line next to the number |
| （這份報告） | CHANGE_21: report, SPEC and STATUS updates, verification screenshots |
