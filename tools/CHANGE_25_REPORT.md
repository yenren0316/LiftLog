# CHANGE_25 訓練報告：報告

- 日期：2026-12-28
- 範圍：`tools/changes/CHANGE_25.md` 的 §1～§5。資料模型、訓練規則、輪替、備份 JSON 的格式都沒有改，不需要資料遷移。
- 驗證環境：在 Linux（Swift 6.2 容器，沒有 Xcode）上寫和做第一輪驗證（第 1 節），2026-12-28 在 Mac 上完成其他的驗證（第 2 節），通過後合回 `main`。
- 更新的文件：`SPEC.md`（開頭摘要、第 6 節歷程、第 13 節開發用參數）、`CLAUDE.md`（共用做法）、`tools/STATUS.md`（開頭的狀態、進度表、導覽地圖）、`tools/changes/`。

## 1. 已經驗證的（Linux）

| 項目 | 結果 | 驗證方式 |
|---|---|---|
| 新的單元測試 | 通過，24 個 | `TrainingReportTests`。真的程式碼，只有 SwiftData 換成替身 |
| 受影響的舊測試 | 通過，連同新的共 130 個 | 組的寫法、訓練狀態、訓練次數、建立菜單、替代、48 小時、估算 1RM、體重等 12 個測試檔 |
| 測試抓得到錯 | 通過 | 故意改壞 6 處（區間天數、前一段天數、90 天的起點、只做過 DE、補打勾、負重量），每一處都有測試失敗 |
| 新畫面的型別 | 通過 | `TrainingReportSheet` 用簽名相同的 SwiftUI 替身編譯；不能代替 Xcode 的建置 |
| 全部 Swift 檔的語法 | 通過 | Debug 和 Release 兩種條件 |
| 開發用參數都在 `#if DEBUG` 裡 | 通過，43 處 | 腳本 |
| S1 沒有評語或建議 | 通過 | 逐字看過卡片和 Markdown 的所有固定文字；計算只在 `TrainingReport` |
| 計算時間 | 4 週約 3～6 ms、兩年（199 次訓練）約 8～23 ms | Linux 桌機，不是手機；不含從資料庫讀取 |

規格要求的單元測試：

| 規格要求 | 測試（`TrainingReportTests`） |
|---|---|
| 開始日 00:00、結束日 23:59 算進去，前後一天不算 | `periodIncludesBothEndsInFull` |
| 前一段天數相同、不重疊 | `previousPeriodIsAdjacentAndEquallyLong` |
| 天數和「訓練狀態」相同 | `volumeMatchesTrainingStatus`（組數、有氧分鐘也一起比；「只有有氧也算」開和關都測） |
| 主項：ME 有值、只做過 DE、區間前沒有紀錄 | `mainLifts`、`estimateWindows` |
| 五種組、kg 和 lbs、缺次數 | `fiveKindsOfSets`、`negativeLoadReadsAsAssistance`、`poundsUseTheSameRoundingAsTheApp`、`missingValuesShowAQuestionMark`、`headerNamesTheUnit` |
| 組完成間隔：一般、補登、沒有時間資料 | `intervals`、`intervalLineOnlyWhenKnown` |
| 沒填的段落不出現 | `emptySectionsAreLeftOut`、`emptyPeriod` |
| 整份 Markdown 和固定範例相同 | `wholeMarkdown` |

另外測了：自訂日期的範圍、民國曆的手機、跨年的日期、體重變化、使用者文字照原樣、從資料庫讀取、檔案內容和複製的文字相同。

## 2. Mac 驗證結果（2026-12-28）

環境：Xcode 27.3、iPhone 17 Pro 模擬器。App 和測試的程式碼沒有因為驗證而修改。

| 標準 | 內容 | 結果 | 驗證方式 |
|---|---|---|---|
| G1 | 三種 clean build 0 error、0 warning | 通過 | Debug（含測試）、Release 模擬器、Release 實機（不簽署） |
| G2 | 全部單元測試和 UI 測試 | 通過，441 個（單元 364、UI 77），其中 3 個是重跑才通過 | 見下面 |
| V1 | 4 週的報告，三款主題各一張 | 通過 | 截圖逐張看過：沒有截斷、沒有重疊，顏色跟著主題 |
| V2～V4、E_report | 自訂區間、鍵盤開著、系統分享、沒有訓練的區間 | 通過 | `TrainingReportUITests` 的附件；分享的是 `.md` 檔 |
| 空資料 | 完全沒有紀錄 | 通過 | `E_report_nodata.png` |
| 順暢 | 8 週和兩年的區間，切換時不頓 | 模擬器通過，手感等實機 | `testTwoYearsUpdatesQuickly`：每次切換 3 秒內更新 |
| 歷程穩定性 | 四組連拍比對 | 通過，四組都「全部相同」 | `stability_pixel_compare.txt` |
| 範例報告 | 在模擬器上重做 | 通過 | `-dumpReport` 寫出來的和 Linux 上的 `sample_report.md` 只差匯出時間那一行 |
| 安裝 | 更新簽署並安裝 | 合回 main 之後，手機接上再做 | |

G2 的細節：
- 為了縮短時間，分成兩組在兩台 iPhone 17 Pro 模擬器上同時跑（一組用 `-only-testing`，另一組用同一份名單 `-skip-testing`，合起來是全部），每一組內部不平行。
- 第一次 438 個通過、3 個失敗，都是舊的 UI 測試，不在這一輪改的畫面：`ChartSelectionUITests.testTapOnCardioChartSelectsAWeek`、`CurrentSetPanelUITests.testEveryKindOfSetUsesThePanel`、`SubstituteUITests.testStartingWithASubstituteAndReplacingItDuringTheWorkout`。
- 看過失敗的紀錄和錄影：都是點擊送出後畫面完全沒有反應，和 CHANGE_24 兩台同時跑時漏點擊的樣子相同（為什麼會漏還沒查到）。
- 這 3 個在一台模擬器上單獨重跑，各 2 次，6 次都通過。沒有改測試，也沒有把失敗略過。

V1 的啟動參數：`-demoData YES -startTab 1 -openReport YES -reportRange 4 -theme.id mist`（`ivory`、`ember`）。

## 3. 自行決定的事項

內容
1. 標頭多一行「寫法」：啞鈴和壺鈴是單顆重量、單邊動作的次數是單邊、「輔助」「+」「？」的意思、組完成間隔包含做組的時間。這些在 App 裡看得到，讀檔案的人不知道。
2. 摘要多一行「有氧：N 分鐘；前一段：M 分鐘」，兩段都是 0 時不寫。
3. 完成組數不含熱身，也不含有氧，和「訓練狀態」同一個定義，文字寫「（不含熱身和有氧）」。範例寫的是「（不含熱身）」。分類表同樣不列有氧，其他 8 類都列，0 也列。
4. 沒有任何完成組的訓練整次不算；區間裡只有這種訓練時視為沒有訓練。
5. 主項表的順序：下肢、上肢，各自照 ME 輪替、DE 輪替；不在輪替表的（替代）排最後。
6. 做過 ME 但沒有可以估算的組（例如都超過 10 下）寫「—」。不是重量型的動作也寫「—」，和動作詳情一樣。
7. 體重只有一筆時寫「72（12/26，共 1 筆）」。卡片的變化用畫面上四捨五入後的兩個數字相減，才會和「72.4 → 72」對得起來。
8. 日期和區間結束日不同年時加上年份。一律西元，手機設定民國曆也一樣。
9. 組完成間隔：任何一組的完成時間等於（或晚於）訓練結束時間時也整行不寫。事後補打勾、「全部標為完成」的組，App 把完成時間記成結束時間，不是真的打勾的時間。
10. 「最後一次各日型」是到匯出時為止，不限區間；沒練過的寫「沒有紀錄」。輪替表不列已封存的動作。

畫面
11. 自訂日期第一次用時從最近 4 週開始，之後記住。開始日改到結束日之後時，結束日跟著移。
12. 「想跟 Claude 說的」和兩個按鈕在同一張卡片裡。
13. 分享的是實體檔案（和「匯出 JSON」同一種做法），相容性比較確定。每次改區間或打字都在背景重寫；還沒寫完的那一瞬間按鈕不接受點擊，不會分享到舊內容。上次的檔案在下次打開報告時刪掉。
14. 複製後按鈕顯示「已複製」兩秒，加上成功的觸覺。
15. 次要按鈕停用時文字改成次要文字色（`PrimaryButtonLabel`）。以前停用時看起來和可以按一樣；目前其他地方沒有停用的次要按鈕，外觀不變。

程式
16. 抽出三個共用的小函式，舊的呼叫端改用它們，行為不變：`PlanHistory.Item.init(_:)`、`TrainingStatus.lastSession(of:in:)`、`SetFormat.cardioFields`。
17. 新增開發用參數 `-openReport`、`-reportRange`、`-dumpReport`。

## 4. 未解決的事項

- 沒有觸發規則 3。
- 示範資料的「腹肌滾輪」沒有重量，它是重量型、器材不是自重，所以寫成「？×10」。照規則是對的，看起來有點怪。
- 兩台模擬器同時跑 UI 測試時偶爾漏點擊（CHANGE_24 就有），原因還沒查到；單獨跑沒有發生。

## 5. 實機確認清單

1. 在 iPhone 上按「分享報告」，選 Claude Duet，確認 .md 檔案傳得出去。
2. 分享和「複製全文」貼上的內容相同，中文正常。
3. 切換 2 週、4 週、8 週和兩年的自訂區間，畫面不頓；第一次打開時的等待可以接受。
4. 挑兩三次訓練，和歷程裡的紀錄對照：組、次數、備註、時長。
5. 主項的「區間前 → 區間內」和動作詳情的紀錄對得起來。
6. 輸入文字時看得到輸入框；點空白處、往下拖都收得起鍵盤。
7. 關掉再打開：區間記住、輸入的文字清空。
8. 系統字級調大時，卡片沒有截斷。

## 6. 檔案

| 檔案 | 內容 |
|---|---|
| `LiftLog/Logic/TrainingReport.swift` | 區間、報告的值、Markdown、背景讀取和寫檔 |
| `LiftLog/Views/History/TrainingReportSheet.swift` | 畫面和卡片 |
| `LiftLogTests/TrainingReportTests.swift`、`LiftLogUITests/TrainingReportUITests.swift` | 測試 |
| `tools/screens/change25/sample_report.md` | 示範資料的報告 |
| `tools/screens/change25/` | 截圖（第 7 節） |

## 7. 截圖索引（`tools/screens/change25/`，乾淨安裝＋示範資料，沒有真實資料）

| 檔名 | 內容 | 標準 |
|---|---|---|
| `V1_report_mist.png`、`V1_report_ivory.png`、`V1_report_ember.png` | 4 週的報告，三款主題 | V1 |
| `V2_report_custom.png` | 自訂區間，開始日和結束日 | V2 |
| `V3_report_message.png` | 輸入「想跟 Claude 說的」，鍵盤開著 | V3 |
| `V4_report_share.png` | 系統分享，檔案是 `LiftLog_….md` | V4 |
| `E_report.png` | 沒有訓練的區間，兩個按鈕停用 | E_report |
| `E_report_nodata.png` | 空資料 | 空資料 |
| `stability_*_1～5.png`、`stability_pixel_compare.txt` | 歷程穩定性的連拍和比對結果 | 歷程穩定性 |

## 8. commit

- `a114bdd` CHANGE_25 §0: archive the request
- `dc33ceb` CHANGE_25 §3, §4: training report values and Markdown
- `1922a83` CHANGE_25 §1, §2: training report sheet from the History menu
- `ae4261b` CHANGE_25: report, SPEC and STATUS updates, sample report
- 這份驗證結果、截圖和文件更新：最後一個 commit
