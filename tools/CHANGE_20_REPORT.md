# CHANGE_20 照設計提案補齊 CHANGE_19 沒做的部分：最終報告

- 日期：2026-12-08～09
- 範圍：設計提案（https://claude.ai/artifact/6qpF1F5sVfXMxZ3RCTf5vg ）裡 CHANGE_19 第一版沒有做的部分，整理在 `tools/changes/CHANGE_20.md`。本週卡的 20 週點點日曆（只改字級）和訓練畫面每一組的表格照使用者同意的建議保留。
  - §0 存原文和範圍。
  - §1 今天：「下一次」卡的主項、建議的原因、動作順序；本週卡的字級。
  - §2 建立菜單：日型和動作數的按鈕、每一格各自一張卡片。
  - §3 訓練中：目前這組的進度圓點、「上一次」、「接下來」。
  - §4 休息畫面。
  - §5 完成畫面的版面。
  - 每一節各自 commit，都是建置成功、全部測試（單元＋UI）通過後才 commit。CLAUDE.md 的執行規則 1～7 照常適用（這次沒有資料遷移，資料模型和備份格式都沒有改）。
- 結果摘要：**五節都完成，收斂標準全部通過，沒有觸發規則 3。**
  - 首頁照舊一個畫面放得下（沒有訓練時本週卡底部離分頁列 37.5 pt、有進行中的訓練時離附屬列 208.2 pt）。
  - §3 第一版的「目前這組」多了三列、高了約 110 pt，表格的第 1 組被擠到畫面最下面，6 個舊的 UI 測試失敗。改成比較緊湊的版面（圓點和「上一次」放進原本的列，只多「接下來」一列，約 60 pt），再調整 4 個依畫面位置的測試（第 3 節）。
  - 同時查到一個 CHANGE_19 就有的問題：手指從重量轉盤上開始往上滑，整個清單捲不動（第 2 節），§3 一起修好。
- 驗證環境：Xcode 27.2，iPhone 17 Pro 模擬器（iOS 26.5），測試一律 `-parallel-testing-enabled NO`。最後的全部測試和截圖在乾淨安裝後用 seed＋示範訓練（`-demoData`），空資料（`-emptyData`）放在最後。
- 文件：
  - `tools/changes/CHANGE_20.md`（原文和整理的範圍）
  - `SPEC.md`：
    - 開頭摘要。
    - 今天的「下一次」卡和本週卡。
    - 建立菜單的日型、動作數、格子。
    - 訓練中畫面的目前這組和轉盤。
    - 休息計時器的休息畫面。
    - 完成訓練的版面。
    - 開發用參數。
  - `tools/STATUS.md`
  - `CLAUDE.md`（共用的做法：捲動內容裡的拖曳不用 SwiftUI 的 `DragGesture`、休息畫面）
  - `tools/CHANGE_15_REPORT.md`（新紀錄在完成畫面最上方）、`tools/CHANGE_19_REPORT.md`（沒有做的休息畫面）：粗體註記
  - 這份報告

---

## 1. 收斂標準的結果

### 建置與測試
| 項目 | 結果 | 驗證方式 |
|---|---|---|
| G1 Debug、Release 0 error 0 warning | **通過** | 最後的程式（`26fdefc`）clean build 三種：Debug（含單元測試和 UI 測試 target，`build-for-testing`）、Release 模擬器、Release 實機（`CODE_SIGNING_ALLOWED=NO`），`grep -c 'error:'`、`grep -c 'warning:'` 都是 0。 |
| G2 全部測試通過 | **通過** | 最後的程式乾淨安裝後跑全部測試：**361 個全部通過**、0 失敗。單元測試 310（48 檔）＋UI 測試 51（23 檔＋共用）。CHANGE_19 結束時 359 個：UI 新增 2（`RestScreenUITests`、`FinishScreenUITests`）；單元測試沒有新增函式，§1 在既有的 `PlanSyncTests`、`TodayCardsTests` 加了檢查。每一節 commit 前的全部測試：§1 359、§2 359、§3 359（第一次 6 個舊的 UI 測試失敗，第二次 3 個，調整後全部通過，見第 3 節）、§4 360、§5 361（完成畫面三張小卡的高度在截圖上不一致，修好後重跑；那一次跑到一半跨過午夜，示範資料是前一天建立的，「臥推（速度）昨天練過」變成「40 小時前練過」，`PlanRulesUITests` 失敗——規則本身是對的，是測試環境的日期；午夜後乾淨安裝重跑全部通過）。最後的截圖又看到建立菜單兩個外觀問題（第 1 節「逐張看過」），修好後再跑全部測試：第一次 `CurrentSetPanelUITests` 往左拖轉盤時重量沒有變（模擬器漏掉手勢；這一步在之前五次全部測試都通過），照 CLAUDE.md 加上「沒變時再拖一次」，重跑 361 個全部通過（`26fdefc`）。 |

G2 的新測試和新檢查：

| 規格要求 | 測試 | 結果 |
|---|---|---|
| 「下一次」卡的原因和建立菜單主項格第一個建議的原因相同 | `PlanSyncTests`（四個日型）：卡片的 `reason` 就是 `PlanRanking.resolve` 主項格的 `candidates.reason`；`TodayCardsTests`：沒有主項時沒有原因 | 通過 |
| 動作順序和建立菜單照建議的格子相同 | `PlanSyncTests`：`StatsSnapshot.nextSequence` 等於建立菜單照建議的每一格（不含有氧），`NextCard.sequence` 用「 → 」連接、第一個是主項 | 通過 |
| 首頁一個畫面放得下 | `TodayLayoutUITests` 兩個：沒有訓練時 37.5 pt、有進行中的訓練時 208.2 pt（CHANGE_19 是 92.2、210.5 pt：主項變成兩行大字、多了原因一行） | 通過 |
| 建立菜單的日型按鈕、動作數按鈕 | `PlanSheetUITests.testDayTypeMenuSwitchesAndRecomputes`：四個日型按鈕只有一個選到，「下一次」的日型有值「下一次」，點每一個都變成選到的、格子重新計算；`PlanRulesUITests`：動作數的按鈕（ME 2 個、DE 3 個）和換日型 | 通過 |
| 目前這組的圓點、上一次、接下來 | `CurrentSetPanelUITests`：有圓點、目前這組是第 1 組；「上一次 55 × 8」；接下來是輔助引體向上；完成第 1 組之後第 1 顆是「已完成」、目前這組換成第 2 組；轉盤和 ＋ 照舊 | 通過 |
| 轉盤只吃左右的拖曳 | `DiscardWorkoutUITests`（照舊）：從畫面中間往上滑 8 次要捲到最底部的「捨棄訓練」——§3 第一版轉盤剛好在畫面中間時這個測試失敗；`CurrentSetPanelUITests`：左右拖曳照樣加重 | 通過 |
| 休息畫面 | `RestScreenUITests`：完成第 1 組後是休息畫面（倒數、下一組「臥推・第 2／3 組」、上面的倒數橫條收起）；+15 之後剩下的時間變多；「看訓練內容」回到訓練畫面、倒數在最上面；再完成一組又是休息畫面，「跳過」回到訓練畫面、沒有倒數 | 通過 |
| 從即時動態完成、重開 App 時不打開休息畫面 **（CHANGE_21 §4 推翻：改成先顯示休息畫面）** | `LiveActivityUITests` 三個（照舊，動態島、鎖定畫面、App 關掉時按「完成這組」，打開 App 是訓練畫面、倒數在最上面） | 通過 |
| 完成畫面的版面 | `FinishScreenUITests`：「訓練完成」置中（差不到 2 pt）、在三張小卡上面、小卡有時長、動作、組；「完成」在最下面，往上捲時位置不變；按「完成」關閉。`NewRecordUITests`：「訓練完成」下面是新紀錄。`WorkoutSheetUITests`：完成畫面照樣不能往下拖關閉 | 通過 |

### 程式碼檢查
| 項目 | 結果 | 驗證方式 |
|---|---|---|
| 顏色都是主題 token | **通過** | 沒有新的 token。日型按鈕用 `.tactile`（強調色、`accentLip`）；動作數的按鈕選到時是主要文字色的底；圓點：完成 `done`、目前這組 `accent` 外框、之後 `field`；休息環 `textPrimary` 在 `field` 上；完成畫面的小卡是 `.card`。強調色只在按鈕、選取、建議（主項、原因）、「下一次」和連結（「看訓練內容」）。 |
| 共用的做法 | **通過** | 原因和動作順序來自 `PlanRanking.resolve`（和建立菜單同一個）；完成一組只有 `WorkoutService.complete`；休息畫面的「下一組」是即時動態的 `ContentState.make`、倒數是 `RestTimer` 和系統的計時文字；「上一次」是表格的 `setHints`；按鈕是 `.tactile`、`.pressable`、`PrimaryButton`；觸覺都是 `.sensoryFeedback`。 |
| DEBUG 參數都在 `#if DEBUG` 裡 | **通過** | 腳本列出 38 個 `UserDefaults.standard.<bool｜string｜integer｜double｜object>(forKey: "字面值")`，都在 `#if DEBUG` 區塊內。這次沒有新增參數。 |

### 畫面驗證（`tools/screens/change20/`）
| 項目 | 結果 | 截圖與說明 |
|---|---|---|
| V1 今天 | **通過** | `V1_today.png`：輪替環下面小字「主項」、大字強調色「前蹲舉」和「熟悉日」，下一行「建議」膠囊和「輪替的下一個（上次：傳統硬舉）」（和建立菜單主項格的原因相同，見 `V2_plan.png`），再下一行「2 個動作・前蹲舉 → 單腳 RDL」；本週卡標題和「1 天・24 組」同一個字級。`V1_today_active.png`：有進行中的訓練時照舊是「進行中」「繼續」。 |
| V2 建立菜單 | **通過** | `V2_plan.png`：四個日型按鈕（ME 下肢是選到的強調色、下面「下一次」）、動作數三個按鈕（2 個浮起來）和跑步機的開關卡片、每一格一張卡片（主項名稱比較大、右邊「換」的圖示）。`V2_plan_<日型>.png` 四張：換日型後格子重新計算。`V2_plan_menu.png`：點整張卡片照樣打開候選的 Menu。 |
| V3 目前這組 | **通過** | `V3_workout.png`、`V3_workout_current_set.png`：「目前這組」右邊三顆圓點（第 1 組強調色外框）、大字重量右邊「上一次 55 × 8」、按鈕下面「接下來 輔助引體向上 5 組・上次 −19 kg」，下面看得到表格。`V3_workout_dialed.png`、`V3_workout_after_complete.png`：完成第 1 組後第 1 顆是勾勾、第 2 顆外框。 |
| V4 休息畫面 | **通過** | `V4_rest_screen.png`：大的倒數環「休息 1:24」「共 1:30」、−15／+15／跳過、「下一組 臥推 第 2／3 組 55 kg × 8」、「看訓練內容」。`V4_rest_back_to_workout.png`：回到訓練畫面，倒數橫條在最上面。 |
| V5 完成畫面 | **通過** | `V5_finish.png`、`V5_finish_scrolled.png`：置中的「訓練完成」和訓練名稱、新紀錄、三張小卡（「1:00:00」縮小但三張一樣高）、各動作、今天體重、最下面固定的「完成」。`V5_finish_new_record.png`：新紀錄的手繪圈在「訓練完成」下面。 |
| 歷程穩定性（每輪重跑） | **通過** | 紀錄、統計、動作庫第 1 層、分類清單（核心）各 0.5 秒連拍 5 張，遮掉最上面 200 px 比對都「全部相同」（`stability_pixel_compare.txt`）。 |
| 空資料 | 通過 | `E_today.png`（「主項」下面是「—」、沒有原因和動作順序、「2 個動作」）、`E_plan.png`（日型按鈕、每一格的卡片，沒有候選的格子照舊寫「沒有符合的動作，這一格會略過」）。 |

逐張看過：
- 沒有不該有的截斷或重疊。看截圖時修了三個外觀問題：
  - 完成畫面的時長「1:00:00」縮小時那張小卡比另外兩張矮約 4 pt：在 §5 的 commit 前修好（數字的高度固定）。
  - 建立菜單選到的動作數按鈕（「2 個」）字下面有一道灰色的影子：陰影加在整個按鈕上，字也被畫了影子。§2 commit 前看截圖時漏掉，最後的截圖才發現；改成只在底上畫陰影（`26fdefc`）。
  - 建立菜單每一格右邊的「換」佔掉一整欄，主項的「熟悉日：逐步加到順手的 5 下，不衝極限」在「不」後面斷行：圖示改到右上角，只有角色和名稱讓開它，處方用整張卡的寬度（`26fdefc`）。
- 顏色都是主題 token。
- 首頁一個畫面放得下。
- 截圖都是乾淨安裝＋示範資料，沒有真實資料。

---

## 2. 規格要求查的原因

### 2-1. §3 第一版讓 6 個舊的 UI 測試失敗
- 怎麼查：失敗的位置都是「找不到表格的某一列」或「點不到某個字」。看 UI 測試的截圖量位置：CHANGE_19 的「目前這組」約 320 pt 高，表格第 1 組在 y ≈ 712 pt；§3 第一版多了圓點一列、「上一次」一行、「接下來」一列，約高 110 pt，第 1 組到了 y ≈ 822 pt（畫面可見到約 840 pt）。休息時最上面還有約 80 pt 的倒數橫條，第 1 組就完全在畫面外；清單是 lazy 的，畫面外的列不存在，測試找不到。打開鍵盤時清單往上捲得更多，說明列和日期捲到畫面外。
- 查到什麼：不是功能壞掉，是面板太高。處理：
  - 圓點放進「目前這組」那一列的右邊（取代「第 N 組」），「上一次」放在大字重量的右邊，只多「接下來」一列（約 60 pt）。
  - 依畫面位置的測試改成先把那一列捲進畫面，或點附近的字（第 3 節）。

### 2-2. 手指從重量轉盤上開始往上滑，清單捲不動
- 怎麼查：`DiscardWorkoutUITests` 從畫面中間往上滑 8 次都到不了最底部。§3 第一版的轉盤剛好在畫面中間（y ≈ 437 pt）；CHANGE_19 時那裡是大字的重量，所以以前沒有被測到。
- 查到什麼：轉盤用的是 SwiftUI 的 `DragGesture(minimumDistance: 2)`，手指一碰到就被它拿走，上下滑也一樣，清單捲不動。和 CHANGE_10 §0-1 圖表的問題相同（那次改用 UIKit 的手勢）。
- 處理：改成 UIKit 的 pan（`HorizontalPanRecognizer`）：
  - 還沒開始時，手指上下移動比左右多（超過 4 pt）就失敗，交給清單。
  - 清單的 pan 要等它失敗才開始，左右拖曳時清單不會搶走。
  - 改完 `DiscardWorkoutUITests` 不用改就通過，左右拖曳的 `CurrentSetPanelUITests` 照樣通過。
  - 這個問題 CHANGE_19 就有，手機上從轉盤開始往上滑應該也捲不動，這次一起修好（第 6 節請實機確認）。

---

## 3. 改寫或刪除的舊測試
| 測試 | 改了什麼 | 原因 |
|---|---|---|
| `PlanSheetUITests.testDayTypeMenuSwitchesAndRecomputes` | 從「換日型」的 Menu 改成點四個日型按鈕（`dayType-<日型>`），檢查只有一個選到、「下一次」的值 | §2 日型改成按鈕 |
| `PlanRulesUITests` | 動作數從分段控制改成按鈕（`planCount-2`／`-3` 的 isSelected）；換日型改成點按鈕 | §2 |
| `CurrentSetPanelUITests` | 「第 1 組」「第 2 組」的文字改成看圓點（label「第 1 組」、value「目前這組／已完成」）；「上一次」改成 `previousSet`；完成之後先按「看訓練內容」（§4），再把表格的第 1 組捲進畫面；往左拖轉盤時重量沒變就再拖一次（模擬器偶爾漏掉手勢，CLAUDE.md 允許每一步重試一次） | §3 圓點取代「第 N 組」、表格在比較下面；§4 完成後是休息畫面 |
| `KeyboardUITests.testWorkoutFieldsDismiss` | 點空白處收起鍵盤：從標題下面的日期改成表格上面的欄名「上一次」 | §3 打開鍵盤時日期捲到畫面外 |
| `KeyboardUITests.testWorkoutBlankAreasDismiss` | 「說明列」那一步改用輔助引體向上的說明列（先捲到那張卡片） | §3 打開臥推的鍵盤時臥推的說明列捲到畫面外 |
| `LiveActivityUITests`（三個共用的 `verifyTheAppShowsTheCompletedSet`） | 打開 App 後先把表格的第 2 組捲進畫面，再檢查第 1、2 組 | §3 休息時倒數橫條＋目前這組，表格在畫面外。第一次只捲到第 1 組，第 2 組還在畫面外（第二次修） |
| `NewRecordUITests` | 位置判斷改成「訓練完成」在新紀錄上面；截圖名稱 V5 | §5 版面 |
| `UITestSupport` | 新增 `scrollIntoView`（從左邊的留白開始慢慢往上拖，不碰到轉盤）、`nearestText(above:)` | 上面幾個測試共用 |

沒有刪除的測試。

---

## 4. 自行決定的事項

### §1 今天
1. 原因用建立菜單主項格第一個建議的原因（`PlanRanking.resolve`，存在 `StatsSnapshot.nextReason`）；沒有主項時沒有原因那一行。
2. 動作順序不含有氧（跑步機已經在「・跑步機 30 分鐘」裡）；一行放不下時字縮小到 75%，不換行（首頁要一個畫面放得下）。
3. 「主項」的名稱 `.title` heavy、熟悉日或建議重量 `.headline`，都是強調色（建議值）；原因也是強調色，和建立菜單「建議」膠囊後面的原因一樣。
4. 本週卡的標題和數字都用 `.headline`，數字是 rounded 等寬；點點日曆不動。

### §2 建立菜單
5. 日型按鈕每個寫兩行（小字「ME」、大字「下肢」），四個並排放得下；「下一次」的日型是 `PlanDefaults.dayType`（和「下一次」卡同一個），選到別的日型時小字照樣留在原本的位置。
6. 動作數選到的按鈕用主要文字色的底和底下的陰影（「浮起來」，陰影只畫在底上），不用強調色：一個畫面裡日型已經是強調色的實體按鈕，兩組都用強調色分不出主次。
7. 每一格的卡片整張是系統 Menu 的標籤（`.menuStyle(.button)`、`.tapCard`），右上角「換」的圖示只是外觀（只有角色和名稱讓開它）（VoiceOver 不念），點卡片的任何地方都打開候選；有氧那一格不能點，沒有圖示。
8. 跑步機的開關文字從「跑步機 30 分鐘」縮成「跑步機 30 分」，和三個按鈕放在同一列。

### §3 訓練中
9. 圓點放在「目前這組」那一列的右邊（26 pt），取代 CHANGE_19 的「第 N 組」文字（目前這組的圓點有強調色外框和組號）；一列放不下（組數很多，iPhone 17 Pro 大約 10 組以上）時換到下一行；只有一組時照舊寫「第 1 組」。
10. 「上一次」放在大字重量的右邊，重量從置中改成靠左。
11. 「接下來」的內容：下一個動作的名稱、這次的組數、`advice` 的重量文字（「上次 45 kg」或「建議 32.5 kg」）；點了捲到那個動作。最後一個動作沒有這一列。 **（CHANGE_24 §2 拿掉「接下來」：下一個動作就是正下方那張卡，內容相同。）**
12. 轉盤的手勢改成只吃左右的 UIKit pan（第 2-2 節）。 **（CHANGE_21 §5-3 換掉：重量尺改成系統的橫向 ScrollView，`HorizontalDragGesture` 刪掉。）**

### §4 休息畫面
13. 休息畫面蓋在訓練畫面的內容上面（同一個 sheet 裡的 overlay），不是另一個 sheet：上面的「縮小」、計時器、「完成」照舊可以按，也不多一層。
14. 只有「在訓練畫面打勾，而且這一下開始了休息」才打開：自動休息關掉、或打勾的是最後一組（沒有下一組，不開始休息）時不打開；從計時器按鈕手動開始也不打開。 **（CHANGE_21 §4 推翻：休息中訓練畫面每次出現都先顯示休息畫面，從即時動態完成、重開 App、手動開始都一樣；「看訓練內容」之後點倒數條回到休息畫面。見 CHANGE_21 報告第 6 節第 15、16 條。）**
15. 打開時頂部的倒數橫條收起來，回到訓練畫面時再出現（同一個倒數，不會兩個一起出現）。
16. 環是主要文字色在 field 上（休息倒數是中性的，CHANGE_13 §3）；「跳過」是強調色的實體按鈕（按鈕），−15、+15 是中性的實體按鈕；「看訓練內容」是強調色的文字連結。
17. 環每 0.5 秒畫一次（`TimelineView`），數字是系統的計時文字自己跳秒，不用一直跑的動畫。

### §5 完成畫面
18. 拿掉 `checkmark.seal`，「訓練完成」和訓練名稱置中（照提案）。
19. 「總時長」改成「時長」（小卡比較窄）；三張小卡數字的高度固定，「1:00:00」縮小時三張一樣高。
20. 「完成」用 `safeAreaBar` 固定在最下面（和建立菜單的「開始訓練」一樣）；輸入今天體重時收起來，鍵盤上方不放「完成」（CHANGE_10 §1）。
21. 新紀錄從最上方移到「訓練完成」下面（推翻 CHANGE_15 §4「最上方」，舊報告加了註記）。

---

## 5. 未解決的事項
- 沒有。**沒有觸發規則 3**：
  - §3 的版面和測試，同一個條件修了 2 次就通過：第一次改緊湊的版面加調整測試，第二次是 LiveActivity 的測試要捲到第 2 組。
  - §5 小卡的高度修 1 次。
- 設計提案裡還沒有做的：轉盤的甩動慣性（CHANGE_19 第 4 節第 1 條，這次的範圍沒有包含），看實機的手感再決定。
- CHANGE_11 留下的兩個 DEBUG 小問題照舊：
  - `-emptyData` 之後再用 `-demoData`，動作沒有輪替順序。
  - `-scrollToBottom 分類` 的最後一列在分頁列後面。

---

## 6. 實機確認清單
1. **今天**：「主項」大字、原因、動作順序好不好讀；一行的動作順序在你的真實菜單（名稱比較長）會不會縮得太小；首頁一個畫面放得下。
2. **建立菜單**：四個日型按鈕和三個動作數按鈕好不好按、手感；每一格的卡片點了打開候選的 Menu。
3. **訓練中**：
   - 圓點和「上一次」「接下來」好不好讀；「接下來」點了捲到下一個動作。
   - **從轉盤開始往上或往下滑，清單要能捲動**（CHANGE_19 時捲不動）；左右撥轉盤照舊。
4. **休息畫面**：
   - 在訓練畫面打勾或按「完成第 N 組」後出現；倒數環、−15／+15／跳過、下一組。
   - 「看訓練內容」回到訓練畫面、倒數在最上面；倒數結束時自己收起（有震動）。
   - 從動態島或鎖定畫面完成時不打開（打開 App 只有最上面的倒數）。
   - 會不會太常出現、擋住你想做的事（例如想馬上改下一組的重量）。
5. **完成畫面**：版面、手繪圈、三張小卡；「完成」固定在最下面，輸入今天體重時收起來。
6. **整體**：設計提案是不是都到位了，接下來哪裡要再調。

---

## 7. 截圖索引（`tools/screens/change20/`）
| 檔名 | 內容 | 標準 |
|---|---|---|
| `V1_today.png` | 今天：輪替環、「主項」大字和原因、動作順序、本週卡 | V1 |
| `V1_today_active.png` | 有進行中的訓練：「進行中」「繼續」 | V1 |
| `V2_plan.png` | 建立菜單：日型按鈕、動作數按鈕和跑步機、每一格的卡片（右上角「換」） | V2 |
| `V2_plan_<meLower｜meUpper｜deLower｜deUpper>.png` | 四個日型各自的菜單 | V2 |
| `V2_plan_menu.png` | 點卡片打開候選的 Menu | V2 |
| `V3_workout.png` | 訓練畫面：圓點、上一次、接下來、表格 | V3 |
| `V3_workout_current_set.png`、`V3_workout_dialed.png`、`V3_workout_after_complete.png` | 目前這組的轉盤、＋、完成第 1 組之後 | V3 |
| `V4_rest_screen.png` | 休息畫面 | V4 |
| `V4_rest_back_to_workout.png` | 「看訓練內容」之後，倒數在最上面 | V4 |
| `V5_finish.png`、`V5_finish_scrolled.png` | 完成畫面的版面、往上捲時「完成」不動 | V5 |
| `V5_finish_new_record.png` | 新紀錄的手繪圈在「訓練完成」下面 | V5 |
| `stability_<records｜stats｜library｜category>_1～5.png` | 捲到底部後每 0.5 秒連拍 | 歷程穩定性 |
| `stability_pixel_compare.txt` | 四組都「全部相同」 | 歷程穩定性 |
| `E_today.png`、`E_plan.png` | 空資料的今天、建立菜單 | 空狀態 |

`V1_today_active`、`V2_plan_*`、`V3_workout_*`（`V3_workout.png` 以外）、`V4_*`、`V5_finish_scrolled`、`V5_finish_new_record` 是 UI 測試（最後一次全部測試）的附件，其他是 `simctl io screenshot` 配合 DEBUG 參數。全部是乾淨安裝＋示範資料，空資料在最後。

---

## 8. commit 列表
```
ea447fd CHANGE_20 §0: save the request and the scope
f82535a CHANGE_20 §1: the Today card's main lift, reason and exercise order
977438d CHANGE_20 §2: day-type keys, count keys and one card per slot in the plan sheet
32dbb55 CHANGE_20 §3: set dots, last time and up next in the current-set panel
6f30141 CHANGE_20 §4: a rest screen after completing a set in the workout screen
938279c CHANGE_20 §5: the finish screen layout from the design proposal
26fdefc CHANGE_20 §2: keep the count key's shadow off its text, give slot details the full card width
（這份報告、SPEC、STATUS 和截圖的 commit）CHANGE_20: report, SPEC and STATUS updates, verification screenshots
```
