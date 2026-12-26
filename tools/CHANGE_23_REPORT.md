# LiftLog UI 評估與第一版改動

2026-12-22 · `feat/change-23-ui` · 基底 `main` 的 `580616b` · 2026-12-23 在 Mac 驗證通過（文末）

**在健身房打開 LiftLog，第一眼應能決定今天練什麼。練到一半，第一眼應能核對這組要記的數字。** 這次也整理了統計頁並更新配色。維持三分頁與本機儲存，沒有改訓練處方或資料格式。

## 1. 首頁先顯示能採取的下一步

[原首頁](screens/change20/V1_today.png)把 196 pt 輪替環放在第一個動作前，主項名稱在順序中又出現一次。[空資料](screens/change21/E_today.png)還顯示兩個預設動作，但[菜單](screens/change21/E_plan.png)兩格都沒有候選，無法直接開始。

- 首頁保留日型、主項、熟悉日或目標、實際可用動作數、跑步機時間。按「查看菜單」才進入選擇畫面，確認「開始訓練」才寫入訓練。常用路徑維持兩次點按。
- 「菜單細節與輪替」收起順序、原因與輪替環。預覽另一個日型不會改變建議，正式切換仍在菜單。安全提示保留在菜單和訓練中。
- 沒有可用動作時直接去動作庫。只有部分候選時，用快照裡實際選到的格子計數，菜單仍允許換日型或自由選動作。已有訓練時「繼續」優先。

## 2. 本週看進度，完整紀錄仍找得到

[原本的訓練狀態](screens/change19/S_training_status.png)有目標，首頁只有天數和組數。改為首頁就顯示「1 / 2 天・24 組」及本週七格。格子裡不放文字，星期留在格外，VoiceOver 仍可讀出部位。七格與天數都讀 `countedDays`。沒有紀錄時用一行說明取代空格。

點本週卡打開訓練狀態，查看上週同期、部位、有氧、完整日曆與輪替明細。完整日曆仍讀 `dayRegions`，即使關閉「只有有氧的訓練也算」，純有氧紀錄也保留。代價是查看長期分布多一次點按。

## 3. 訓練中只強調完成這組

[原訓練畫面](screens/change21/V1_workout_focus.png)右上角「完成」與下方「完成第 1 組」都是橘色按鈕。「接下來」的日期在右邊被截斷。

- 右上角改為次要按鈕「結束訓練」。底部維持「完成第 N 組・重量 × 次數」。保留未完成組的確認選項。
- 組號和新增一組維持 26 pt 圖案，點按範圍各 44 × 44 pt，寬度不足換行。下一個動作與上次紀錄分行，保留點按切換。**（CHANGE_24 §2 拿掉「接下來」這一列，改點正下方的卡片切換。）**
- 上次表現、直接輸入、重量尺、預填和[自動休息](screens/change21/V6_rest_screen.png)已具備實用價值，沿用原流程。

## 4. 三款主題

使用者看過多輪示意圖後，依自己提供的四張參考圖選了三款，在「設定 → 外觀」切換。原本的石墨六款和第一版的夜海薄荷全部移除。

- 霧藍（預設）、象牙白、暖橘各有自己的底色、強調色、狀態色和部位色，色碼在 `SPEC.md` 9-1。
- 數字和名稱是白色，單位和說明是灰色，顏色只在按鈕、標記和圖表。首頁主項改白色，建議重量放在膠囊裡。
- 頻率和有氧的長條只亮最新一段，點選時改亮選到的那一段。
- 舊主題啟動時換成相近的新主題：石墨橙、暖沙 → 暖橘；石墨銀、純黑 → 象牙白；其他 → 霧藍。舊備份用同一份對應。
- 象牙白的強調色接近白色，系統開關的白色圓鈕會看不到，開關改用較暗的灰（`switchOn`）。

## 5. 統計頁先看力量和訓練頻率

[原統計畫面](screens/change19/V5_stats.png)同一個主項有切換鈕、大圖與清單三份資訊。保留橫向切換和一張大圖，拿掉小圖清單及閒置動作計數。動作詳情跟隨選取。比較所有主項需要逐個切換，換來的是不捲過一整串動作也能看到頻率。

- 主項標明近 90 天最佳估算 1RM 和近 12 週的每週最佳。有基準才顯示四週差值，避免把缺資料顯示成持平。
- 週和月各自顯示目前天數與前 12 個完整期間平均。週目標與平均只保留一次，圖中移除兩條參考線。
- 體重、跑步機、平衡收在同一張卡。體重可直接新增，展開時才算移動平均。跑步機、平衡沒近期資料時隱藏，原始紀錄保留。

## 哪些交給本機處理

| 情境 | 直接顯示 | 需要時查看 | 本機自動處理 |
|---|---|---|---|
| 排菜單 | 主項、當天目標、能做幾個動作 | 推薦原因、換動作、順序與輪替 | 48 小時判斷、候選排序、排除已封存和重複動作 |
| 記錄一組 | 本組數字、上次表現、安全提示、完成 | 組別編輯、每格重量、其他動作 | 預填、單位換算、找下一組、啟動倒數 |
| 看進度 | 本週天數與目標、組數 | 完整日曆、估算 1RM、部位分析、訓練頻率 | 合併同日紀錄、計算目標、更新統計快照 |
| 管理資料 | 存檔失敗與需本人處理的警告 | 匯出、還原、備份清單 | 自動備份、遷移標記、快取與小工具更新 |

以上包含既有能力。SwiftData 繼續保存原始資料，`StatsCache` 重用 `PlanRanking.resolve` 的第一格，省去同一次快照裡額外的主項排序。沒有新增伺服器、網路傳輸或資料遷移。這裡的本機運算不代表切到背景執行緒。

## 參考與下一輪建議

- [Apple 按鈕指南](https://developer.apple.com/design/human-interface-guidelines/buttons)建議突出主要動作，一般點按區至少 44 × 44 pt。[漸進揭露指南](https://developer.apple.com/design/human-interface-guidelines/disclosure-controls)支持把較少使用的細節放在相鄰的展開控制下。
- [Hevy 的上次表現](https://www.hevyapp.com/features/track-exercises/)可在輸入當下比較與重用數值。LiftLog 已有預填，保留日期方便判斷參考價值。
- [Strong 的休息計時器](https://help.strongapp.io/article/231-rest-timer)在完成一組後自動開始，提供展開、調整和跳過。LiftLog 已具備這些操作，這輪保留。
- [Fitbod 的推薦與替換](https://help.fitbod.me/hc/en-us/articles/360004429814-How-Fitbod-Creates-Your-Workout)讓系統處理候選排序，使用者仍可調整動作。合併 CHANGE_22 後，建議實測器材被占用時能否快速找到替代動作。可先顯示少數合適替代項，再提供完整清單，保留手動換動作的權利。
## 驗證與自行決定

- 自行決定以「查看菜單」明確區分預覽及開始，保留兩步確認、提供緊湊週曆與完整日曆兩種檢視。既有截圖僅作設計比較。更新了 `SPEC.md` 與 `tools/STATUS.md`。
- Linux 上使用 Swift 6.2 的 `swift-frontend -parse -swift-version 6`，一般與加上 `-D DEBUG` 都通過，涵蓋 187 個 Swift 檔案。`git diff --check` 通過。瀏覽器互動示意在 320、400、590、720 px 寬度以 Playwright 操作，已檢查展開、日曆、空資料、調整組數值與倒數流程。
- 新增 `TodayCardsTests` 的部分候選、空庫、全封存與純有氧計數案例。同步更新 `PlanSyncTests`、`TodayLayoutUITests`、`RotationRingUITests`、`TrainingStatusUITests`、`CurrentSetPanelUITests`、`NewRecordUITests`。
- 第二輪以 Playwright 在 320、390、600、744 px 驗證主項切換、週月切換、摘要開合和七格無字（當時的七款配色已由第 4 節取代）。
- 第三輪（三款主題）：Linux 上用 SwiftUI／UIKit 的替身編譯 `Shared/Theme.swift` 並執行 `ThemeTests`（除了 `Shake` 那一個）和 `ChartEmphasisTests`，全部通過。`HistoryStatsView`、`ThemeSection`、`TodayView`、開關只檢查過語法。更新 `ThemeTests`、`ChartEmphasisTests`、`WidgetSnapshotTests`、`BackupTests`。
- 未解決項目為 Linux 缺少 Xcode 與 iOS SDK，無法型別檢查 SwiftUI、建置、執行上述測試、截取新版原生畫面或更新實機簽署。未觸發三次失敗回退規則。已合併 CHANGE_22（文件三處衝突，兩邊都保留）。合併後在 Linux 執行可獨立編譯的邏輯測試 69 個，全部通過。

### iPhone 17 Pro 驗證清單（寫程式時列的，結果在下一節）

1. 模擬器以示範資料確認首頁預設不需捲動，展開預覽再收合，查看菜單仍是原日型。另以空的測試資料庫確認「前往動作庫」。
2. 對照有氧計數開關，目標天數應與本週七格一致，完整日曆仍可查到有氧。以預設和最大字級查看訓練狀態最後一列。
3. 試三組、五組及八組，確認換行後仍能切換和新增，完成一組不會誤結束訓練。檢查長動作名、上次日期、VoiceOver、休息回到下一組。
4. 在 macOS 依專案指令執行三種 clean build 與全套測試，使用 iPhone 17 Pro 和 `-parallel-testing-enabled NO`。CHANGE_22 已整合，一併驗證替換動作和首頁推薦一致。
5. 在「設定 → 外觀」切換三款，確認首頁、統計、訓練中、小工具都跟著換，象牙白的開關看得到圓鈕。確認舊主題換成對應的新主題。另驗證小工具、增加對比和 VoiceOver。切換主項再開詳情，確認週月平均與單位跟著切換，三個摘要互斥、點圖和捲動正常。

## Mac 驗證結果（2026-12-23）

環境：Xcode 27.3、iPhone 17 Pro 模擬器（iOS 26.5），範圍是 CHANGE_22 和 CHANGE_23 合併後的版本。App 的程式碼沒有因為驗證而修改，只多了 UI 測試 `SubstituteUITests`。

| 標準 | 結果 | 驗證方式 |
|---|---|---|
| 三種 clean build | 通過，都是 0 error、0 warning | Debug（含測試）、Release 模擬器、Release 實機（不簽署） |
| 全套測試 | 通過，405 個、0 失敗、0 略過 | 單元 339、UI 66，`-parallel-testing-enabled NO`。為了縮短時間分成兩組，在兩台 iPhone 17 Pro 模擬器上各跑一組（一組用 `-only-testing`，另一組用同一份名單 `-skip-testing`，合起來是全部）；`SubstituteUITests` 2 個是之後另外跑的 |
| 對比度和色相差 | 通過 | `ThemeTests` |
| 主題切換後 App、小工具、即時動態一致 | 通過 | 三款主題的截圖；切換後小工具讀的快照（`themeID`）跟著換。預覽頁的小型小工具用固定的範例資料，沒有主題，所以一律是霧藍 |
| 舊主題對應到新主題 | 通過 | 模擬器上設成石墨橙再覆蓋安裝新版，啟動後變成暖橘 |
| 舊資料升級 | 通過 | 見 CHANGE_22 報告 V5 |
| 真實資料驗算（R1） | 通過，兩個時間點各 25 項都一致 | `tools/verify_real_data.py compare`（CHANGE_22 改了輪替的計算，腳本同步改過） |
| 歷程穩定性 | 通過，四組都「全部相同」 | `stability_pixel_compare.txt` |
| 空資料 | 通過 | 今天引導到動作庫、統計和建立菜單的空狀態 |
| 開發用參數都在 `#if DEBUG` 裡 | 通過 | 腳本檢查 |

沒有另外驗證的：VoiceOver 實際操作、「增加對比」的畫面、八組的訓練換行（六組的有看過，沒有問題）。

### 自行決定

1. 測試分兩組在兩台同型號的模擬器上跑，每一組內部仍然不平行。

### 未解決的事項

- 沒有。沒有觸發規則 3。

### 實機確認清單

1. 三款主題在健身房燈光下好不好讀，象牙白的開關看不看得清楚。
2. 首頁按「查看菜單」再按「開始訓練」的手感；「菜單細節與輪替」收起來會不會太難找。
3. 訓練中圓點的點按範圍，右上角「結束訓練」會不會誤按。
4. 統計頁切換主項、展開體重／跑步機／平衡的摘要。
5. 主畫面的小工具和鎖定畫面的即時動態有跟著換主題。

### 截圖索引（`tools/screens/change23/`，乾淨安裝＋示範資料，沒有真實資料）

| 檔名 | 內容 | 標準 |
|---|---|---|
| `V1_mist_*`、`V1_ivory_*`、`V1_ember_*`（`today`、`workout`、`stats`、`settings`） | 三款主題的首頁、訓練中、統計、設定 | §1～§5 |
| `V1_mist_appearance.png`、`V1_ivory_appearance.png` | 「設定 → 外觀」的三款主題 | §4 |
| `V1_ivory_plan.png` | 象牙白的建立菜單，開關看得到圓鈕 | §4 |
| `V1_ivory_widget_small.png`、`V1_ivory_live.png` | 小工具（範例資料）和即時動態的預覽頁 | §4 |
| `V2_training_status.png` | 訓練狀態裡的完整日曆 | §2 |
| `V3_plan_de_upper.png`、`V3_library.png`、`V3_library_explosive.png` | DE 上肢的菜單、動作庫、新動作的詳情 | CHANGE_22 |
| `V5_stats_summaries.png` | 統計頁底部合併的摘要 | §5 |
| `C22_V1～V4_*.png` | 替代動作的選單、開始訓練、核心的選單、訓練中換動作 | CHANGE_22 V1～V4 |
| `stability_*_1～5.png`、`stability_pixel_compare.txt` | 歷程穩定性的連拍和比對結果 | 歷程穩定性 |
| `E_today.png`、`E_stats.png`、`E_plan.png` | 空資料 | 空資料 |

### commit 列表

| commit | 內容 |
|---|---|
| `f9ec68c` | CHANGE_22: substitutes for the main lift, full candidate lists, four explosive upper-body exercises |
| `4c0edb8` | CHANGE_23: simplify Today, workout and stats UI; add three switchable themes |
| `e5b4d0b` | Merge feat/change-22-substitutes into feat/change-23-ui |
| （這份報告） | CHANGE_22, CHANGE_23: verify on a Mac, add substitute UI tests, report and screenshots |
