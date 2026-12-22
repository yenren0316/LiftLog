# CHANGE_22 主項的替代動作：報告

- 日期：2026-12-22
- 範圍：`tools/changes/CHANGE_22.md`，§1 主項格的替代、§2 候選全部列出、§3 新增 4 個動作。
- 驗證環境：程式在 Linux 上寫（沒有 Xcode）。2026-12-23 和 CHANGE_23 一起在 Mac 上驗證：Xcode 27.3、iPhone 17 Pro 模擬器（iOS 26.5），**收斂標準全部通過**。
- 文件：`SPEC.md`、`tools/STATUS.md`（開頭的狀態）、`tools/changes/`、`CLAUDE.md`、這份報告。

## 1. 在 Linux 上驗證的

- 改過的 Swift 檔都通過語法檢查（`swiftc -parse`，Swift 6.2；不含型別檢查）。
- 純邏輯在 Linux 的 Swift 6.2 容器裡編譯並測試，35 個全部通過：`PlanTests`、`SubstituteTests`（新）、`RecoveryTests`（去掉要用統計快照的部分）、候選的小字。
  - `SubstituteTests` 在 Linux 上直接讀 `seed.json`，沒有經過 SwiftData。
- `tools/test_parse_log.py` 16 個通過。

## 2. 在 Mac 上驗證的（2026-12-23，和 CHANGE_23 合併後的版本）

| 標準 | 內容 | 結果 |
|---|---|---|
| G1 | 三種 clean build 0 error、0 warning | 通過 |
| G2 | 全部單元測試和 UI 測試 | 通過：405 個，0 失敗（單元 339、UI 66，細節見 CHANGE_23 報告） |
| V1 | DE 上肢的主項選單有兩段，共 7 個 | 通過（`SubstituteUITests`，`C22_V1_main_menu_sections.png`） |
| V2 | 選「單手壺鈴借力推舉」開始訓練：日型 DE 上肢、角色 DE 主項 | 通過（`SubstituteUITests`，`C22_V2_plan_with_substitute.png`、`C22_V2_workout_with_substitute.png`） |
| V3 | 核心的選單列出全部 10 個，小字有器材 | 通過（`SubstituteUITests` 邊捲邊數到 10 個，`C22_V3_core_menu.png`） |
| V4 | 訓練中換動作，主項有「器材被占用時的替代」 | 通過（`SubstituteUITests`，換成爆發伏地挺身後還是 DE 主項，`C22_V4_replace_sheet.png`、`C22_V4_after_replace.png`） |
| V5 | 已經有資料的 App 更新後，動作庫多 4 個動作，舊紀錄不變 | 通過：模擬器上用 CHANGE_21 版建的資料庫覆蓋安裝新版，逐筆比對，訓練、動作、組、體重都沒有改，動作只多了這 4 個 |
| 其他 | 截圖、歷程穩定性、空資料 | 通過，見 CHANGE_23 報告 |

Mac 驗證時新增的測試：UI 測試 `SubstituteUITests` 2 個（V1、V2、V4 一個流程，V3 一個）。
改寫的舊測試：`PlanTests`（拿掉 5 個上限）、`LibraryLayoutTests`（52 → 56）、`BackupTests`（68 → 72）、`PlanMenuTests`（器材的小字）、`PlanSheetUITests`（下肢輔助的選單超過 5 個）。

## 3. 自行決定的事項

1. 替代依標籤判斷（DE「爆」、ME「主」），沒有加新的欄位，所以不用資料遷移，備份格式不變。
2. 內建的「主」動作都已經在 ME 輪替表裡，內建的下肢「爆」動作都在 DE 下肢輪替表裡，所以這三個日型目前沒有替代；自己新增的動作加上標籤就會出現。
3. 上次主項不在輪替表裡（或已封存）時，往前找最近一個在輪替表裡的主項，不再從第 1 個重來。`tools/verify_real_data.py` 同步修改。
4. 輪替表全部都在 48 小時內練過時，建議仍然是輪替表裡最久沒練的，不會自動換成替代。
5. 地雷管沒有自己的器材分類，和現有的「地雷管抗旋轉」一樣記槓鈴，靠名稱區分。
6. 「單手壺鈴擺盪」雖然有「爆」標籤，分類是核心，不列入替代。
7. 新動作的說明是 Claude 寫的，建議請教練確認。
8. 「不照建議，自由選動作」的行為沒有改，照舊不記日型。

## 4. 未解決的事項

- 沒有觸發規則 3。
- 沒有其他未解決的事項。

## 5. 實機確認清單

1. 健身房裡槓鈴被占用時，主項選單的「器材被占用時的替代」找得快不快。
2. 4 個新動作的說明請教練看過（自行決定第 7 項）。
3. 做了替代之後，下一次 DE 上肢的建議是不是接著原來的輪替。
