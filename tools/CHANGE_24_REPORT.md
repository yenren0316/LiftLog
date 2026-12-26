# CHANGE_24 報告：同心圓角、訓練卡片少一層框、從按鈕展開的 sheet

- 日期：2026-12-26
- 範圍：`tools/changes/CHANGE_24.md` 的 §1～§3。只改外觀和轉場，沒有改資料、訓練規則和文案。
- 驗證環境：Xcode 27.3、iPhone 17 Pro 模擬器（iOS 26.5），`-parallel-testing-enabled NO`。
- 更新的文件：`SPEC.md`（開頭摘要、共用元件的圓角規則、訓練畫面、設定和動作庫的轉場、第 13 節）、`CLAUDE.md`（圓角同心、縮起來的動作的外觀、`.zooms`）、`tools/STATUS.md`、`tools/changes/README.md`；CHANGE_20、CHANGE_23 報告裡「接下來」的地方加註記。

## 1. 收斂標準的結果

| 標準 | 結果 | 驗證方式 |
|---|---|---|
| G1 | 通過，都是 0 error、0 warning | Debug（含測試）、Release 模擬器、Release 實機（不簽署）三種 clean build |
| G2 | 通過，410 個（單元 340、UI 70；最後一次全套有 1 個失敗，重跑通過，見下面） | 見下面「測試」 |
| S1 | 通過 | `grep -rnE "cornerRadius: *14"`：`LiftLog`、`Shared`、`LiftLogWidgets` 都沒有。其他寫死的圓角見下面「S1 的例外」 |
| S2 | 通過 | `grep -rnE "接下來\|UpNext\|upNext"`：App 裡沒有，只剩 `CurrentSetPanelUITests` 確認它不存在的檢查 |
| V1 | 通過 | 和 CHANGE_23 的版本並排（同一台模擬器型號、同一份示範資料） |
| V2 | 通過 | 訓練畫面，三款主題 |
| V3 | 通過 | 五種組的面板，六張（重量兩張：一般和負的重量；輔助、自重、計時、跑步機各一張） |
| V4 | 通過 | 展開到一半：UI 測試操作時錄影，取中間的影格 |
| 歷程穩定性 | 通過，四組都「全部相同」 | 四組各連拍 5 張，`stability_pixel_compare.txt` |
| 空資料 | 通過 | `E_*.png` |

### 測試

規格要求的每一項：

| 規格要求 | 測試 |
|---|---|
| cardRadius − cardPadding == buttonRadius | `ThemeTests.innerCornersAreConcentricWithTheCard`（新） |
| 訓練畫面沒有「接下來」 | `CurrentSetPanelUITests.testThePanelIsTheOnlyInput`、`testTappingACollapsedRowFocusesItInPlace` |
| 點縮起來的動作仍然可以切換 | `CurrentSetPanelUITests.testTappingACollapsedRowFocusesItInPlace`（點兩次，第二次是原本「接下來」指的那個動作） |
| 首頁在沒有訓練、有進行中的訓練時都一個畫面放得下 | `TodayLayoutUITests` 2 個 |
| 齒輪和＋打開、關閉後按鈕還在 | `SheetZoomUITests.testTheGearStaysAfterClosingSettings`、`testThePlusStaysAfterClosingNewExercise`（新；按關閉和往下拖各兩次，每次除了點得到，也量截圖確認圖示看得到） |
| 換主題後關閉設定正常 | `SheetZoomUITests.testChangingTheThemeThenClosingSettings`（新；換兩次主題，一次按關閉、一次往下拖） |
| 重量尺捲動、從重量尺往上滑清單、⋯ 選單 | `DialDragUITests`、`CurrentSetPanelUITests.testCardBlankAreaMenuAndScrollingFromTheRuler`（新） |

每一節各自跑過全套才 commit：§1 是 406 個（其中 5 個失敗後重跑通過）、§2 是 407 個一次全部通過、§3 是 410 個（1 個失敗後重跑通過）。過程中失敗過的，都用錄影或時間紀錄查過原因：

| 測試 | 現象 | 查到什麼 |
|---|---|---|
| `RestScreenUITests.testRestScreenAndBarShareTheCountdown` | 倒數差 5 秒，超過允許的 3 秒；CHANGE_23 的版本也會失敗 | 兩次讀數之間剛好過了 5.3 秒，測試沒有算進去。改了測試（第 4 節第 9 條）；修正後的測試在 CHANGE_23 的 App 上也通過，App 的倒數沒有問題 |
| §1 時 `CurrentSetPanelUITests` 3 個、`NewRecordUITests`、`SettingsSheetUITests` | 點了按鈕，畫面沒有反應 | 錄影看得到「完成第 3 組」點下去後畫面不變。其中 3 個在 §1 第一次重跑時又失敗；之後在 CHANGE_23 和 §1 的版本各再跑一次都通過，之後 §2、§3 的全套也都通過。判斷是模擬器漏掉點擊，沒有直接的證據 |
| §3 時 `WeightStepUITests.testDirectInputKeepsAnOffGridValue` | 讀到第 2 組的 55，不是第 1 組的 31.8 | 錄影看得到「跳過休息」點了之後還停在休息畫面，後面的點擊都落空；完成按鈕上的值是 31.8，沒有記錯。那時另一台模擬器正在錄影，負載較高。安靜時在兩台各重跑一次，都通過 |

### S1 的例外（卡片裡其他寫死的圓角）

| 位置 | 值 | 為什麼不改 |
|---|---|---|
| 建立菜單的動作數（`PlanSheet`） | 外 16、內距 4、內 12 | 規格寫明已經同心 |
| 建立菜單的跑步機開關（`PlanSheet`） | 16 | 自己就是一個方塊，不在卡片裡 |
| 編輯過去的訓練的表格（`SetRow`） | 8 | 規格：編輯過去的訓練維持原樣 |
| 主題預覽裡的長條（`ThemeSection`） | 2 | 小圖形，不是按鈕 |
| 小工具預覽頁（`WidgetGalleryView`） | 24、34、44 | 只在 DEBUG，模仿系統的外框 |

## 2. 有沒有「先停下來」

沒有，三節都做完了。§2 有一次接近：

- **現象**：第一版點縮起來的動作時，展開和捲動瞬間跳完，沒有動畫。UI 測試全部通過（它只看結果），是錄影逐格和修改前比較才看到的。
- **原因**：不是卡片外觀，是我把「展開」和「縮起來」合成同一個 `Section`。兩種列的 `.id` 相同，清單當成同一列直接換內容，所以沒有動畫。
- **處理**：還原成原本的兩個 `Section`，只換外觀。再錄一次，淡入淡出、長高、捲到位置都和修改前相同（約 0.25 秒）。原因寫在 `WorkoutEditor.activeSection` 的註解。

行為和修改前的比較：

| 行為 | 結果 |
|---|---|
| 重量尺捲動 | 相同：捲動中每秒卡頓 0.0 → 0.3 ms，放開後 204 → 199 ms（各量一次，`dial_measure.txt`） |
| 從重量尺往上滑，清單會捲動 | 相同，重量不變（UI 測試） |
| 點縮起來的動作，展開並捲到位置 | 相同（UI 測試加錄影） |
| ⋯ 選單 | 相同；點卡片的空白處不會打開它（UI 測試） |

§3 的特別檢查：

| 檢查 | 結果 |
|---|---|
| 在設定裡換主題後再關掉 | 正常：停在「外觀」、關得掉、縮回齒輪、齒輪看得到、可以再打開 |
| 往下拖關閉後按鈕還在 | 正常：sheet 跟著手指縮小，放開後齒輪和＋都回到原位（UI 測試加錄影） |
| 開啟「減少動態效果」 | 正常：`SheetZoomUITests` 3 個都通過；不會放大縮小，打開時直接切換、關閉時淡出 |
| 從其他入口打開設定 | 照系統原本的 sheet（目前只有開發用參數會這樣打開） |

## 3. 刪掉的程式

- `CurrentSetPanel`：`UpNext`、`upNext`、「接下來」按鈕、灰色底和 14 的內距。
- `WorkoutEditor`：`panel` 找下一個動作的程式和 `items` 參數；目前的動作的清單列底色和列內距；縮起來的動作改用 `.tapCard`，不再用 `TapListRow`。
- 測試：`CurrentSetPanelUITests`、`LastTimeUITests` 裡只檢查「接下來」的部分。原本靠它確認的「上次」日期，改看縮起來的那張卡。

## 4. 自行決定

§1
1. 規格沒點名、但也在卡片裡的方塊一起改：動作詳情強度換算表的 1RM 輸入框 10 → `buttonRadius`；設定的主題預覽外框 18 → `buttonRadius`、裡面 12 → `buttonRadius − 6`。
2. 內距 20 → `cardPadding` 的卡片（裡面有按鈕、開關或輸入框）：設定的單位、訓練、備份、自動備份；動作詳情的數據卡、歷史卡、動作說明卡；記錄體重。
3. 只有文字的卡片維持 20：設定的「關於」、動作詳情的頁首和「我的筆記」、完成畫面。所以動作詳情同一頁裡，文字卡和其他卡的內容左緣差 4 pt。
4. 休息倒數條的內距維持 14：規格的算法是膠囊半徑 18 ＋ 14 = 32。

§2
5. 「新增動作」那一列維持系統清單的外觀：規格只點名目前的動作和縮起來的動作。
6. 目前的動作的標題、說明、面板之間的間距是 10 pt，和原本清單列的間距相同。

§3
7. 設定用一個旗標（`WorkoutCoordinator.settingsZoomsFromGear`）記住是不是齒輪打開的。目前 App 裡只有齒輪會打開設定，其他入口是開發用參數。
8. 轉場的命名空間放在 `RootView` 換主題重建的範圍外面，換主題後重建的齒輪才會是同一個來源。

測試
9. `RestScreenUITests.testRestScreenAndBarShareTheCountdown` 的比對方式：它比較兩次讀到的倒數，但沒有算兩次讀數之間經過的時間，模擬器慢的時候隔 5 秒就失敗（CHANGE_23 的版本也會）。改成扣掉經過的時間再比，誤差仍是 3 秒。
10. 測試分兩組，在兩台 iPhone 17 Pro 模擬器上各跑一組，合起來是全部，每一組內部不平行。

## 5. 未解決的事項

- 沒有觸發規則 3。
- 「模擬器漏掉點擊」沒有找到根本原因（第 1 節的表）。看到的幾次都是兩台模擬器同時在跑，但沒有單獨驗證過是不是這個原因。

## 6. 實機確認清單

1. 圓角：首頁、建立菜單、設定的備份卡，卡片和按鈕的圓角看起來是不是一致。
2. 訓練中：少一層框之後，目前的動作夠不夠明顯；拿掉「接下來」之後，會不會想念它。
3. 點縮起來的動作：展開和捲動順不順。
4. 重量尺：左右撥、從尺上往上滑清單。
5. 設定：從齒輪展開、按關閉、往下拖關閉；換主題之後再關掉。
6. 新增動作：從＋展開、取消、往下拖關閉；往下拖和表單的捲動會不會互相干擾。
7. 系統的「減少動態效果」打開時，5 和 6 不會放大縮小。

## 7. 截圖索引（`tools/screens/change24/`，乾淨安裝＋示範資料，沒有真實資料）

| 檔名 | 內容 | 標準 |
|---|---|---|
| `V1_today.png`、`V1_plan.png`、`V1_backup.png`、`V1_rest_bar.png` | 首頁、建立菜單、設定的備份卡、休息倒數條，左邊是 CHANGE_23、右邊是這一輪 | V1 |
| `V1_today_active.png` | 有進行中的訓練時的首頁 | G2（一個畫面放得下） |
| `V2_workout_mist.png`、`V2_workout_ivory.png`、`V2_workout_ember.png` | 三款主題的訓練畫面 | V2 |
| `V3_kind_weight`、`_negative`、`_assisted`、`_bodyweight`、`_timed`、`_treadmill` | 五種組的面板（重量有一般和負的兩張） | V3 |
| `V4_settings_opening.png`、`V4_new_exercise_opening.png` | 設定從齒輪、新增動作從＋展開到一半（錄影的影格） | V4 |
| `V4_settings_dragging.png` | 設定往下拖到一半 | §3 |
| `dial_measure.txt` | 重量尺的流暢度，修改前後 | §2 |
| `stability_*_1～5.png`、`stability_pixel_compare.txt` | 歷程穩定性的連拍和比對結果 | 歷程穩定性 |
| `E_today.png`、`E_plan.png`、`E_stats.png`、`E_library.png` | 空資料 | 空資料 |
| `F1_stats_main_lift_picker.png` | 統計的主項進步，左邊是 CHANGE_23、右邊是修正後 | 追加修正（第 9 節） |

## 8. commit 列表

| commit | 內容 |
|---|---|
| `236d731` | CHANGE_24 §0: archive the request |
| `c5f1d02` | CHANGE_24 §1: concentric corners for cards |
| `e85e5b6` | Tests: compare rest countdowns with the time between readings |
| `e622ef2` | CHANGE_24 §2: one frame less in the workout, no 接下來 |
| `9043be0` | CHANGE_24 §3: open settings and new exercise from their buttons |
| `f22e5b3` | CHANGE_24: report, SPEC and STATUS updates, verification screenshots |
| （第 9 節） | CHANGE_24 follow-up: keep the main-lift picker inside its card |

## 9. 追加修正：主項進步的選單畫到卡片外面

安裝到手機之前使用者回報：統計最上面「主項進步」的橫向選單跑到圖外面。

- **原因**：選單的 `ScrollView` 加了 `.scrollClipDisabled()`，主項多到一列放不下時，超出的膠囊一路畫到螢幕邊緣。CHANGE_23 就有，不是這一輪造成的。示範資料有 5 個主項，之前的截圖就看得到，我檢查時漏看了。
- **修正**（`HistoryStatsView.MainLiftProgressCard`）：拿掉 `.scrollClipDisabled()`；捲動的範圍改成到卡片的邊緣（內容留 `Metrics.cardPadding`），第一個膠囊仍然和標題對齊，超出的部分在卡片邊緣裁掉。其他橫向的清單沒有用 `.scrollClipDisabled()`。
- **測試**：`MainLiftChartUITests.testMainLiftCapsulesStayInsideTheCard`（新）。放大字體後，量截圖上卡片左右兩側的留白，開頭和捲到最後各一次，並確認捲得到最後一個主項。修正前失敗，修正後通過。
- **全套**：411 個（單元 340、UI 71）一次全部通過。之前單獨跑相關的 10 個測試時，`ChartSelectionUITests.testTapOnCardioChartSelectsAWeek` 失敗過一次（點「跑步機」後沒有展開），全套裡通過；和第 1 節同一類，判斷是模擬器漏掉點擊，沒有直接的證據。
- **建置**：Debug（含測試）、Release 模擬器、Release 實機三種 clean build 都是 0 error、0 warning。
- **歷程穩定性**：修正後重跑一次，四組都「全部相同」；結果和第 1 節一樣，截圖沒有換。
