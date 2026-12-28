# CHANGE 原文

每一輪修改的需求原文（在 Claude Code 對話裡提供的 prompt），照錄存檔。實作結果看 `tools/CHANGE_NN_REPORT.md`（CHANGE_07 起才有報告），整併後的規格以 `SPEC.md` 為準。

| CHANGE | 檔案 | 狀態 |
|---|---|---|
| CHANGE_01 | — | **缺**：在更早的對話裡提供，這台電腦上沒有那段對話紀錄 |
| CHANGE_02 | — | **缺**：同上 |
| CHANGE_03 | — | **缺**：同上 |
| CHANGE_04 | — | **缺**：同上 |
| CHANGE_05 | — | **缺**：同上 |
| CHANGE_06 | `CHANGE_06.md` | 從對話紀錄還原（原文沒有標題，依 SPEC.md 補上） |
| CHANGE_07 | `CHANGE_07.md` | 從對話紀錄還原，含後來補上的執行規則 7 |
| CHANGE_08 | `CHANGE_08.md` | 從對話紀錄還原，含同一則訊息裡追加的鍵盤需求 |
| CHANGE_09 | `CHANGE_09.md` | 從對話紀錄還原 |
| CHANGE_10 | `CHANGE_10.md` | 從對話紀錄還原 |
| CHANGE_11 | `CHANGE_11.md` | 照錄（開頭是同一則訊息裡的三點補充，衝突時以補充為準） |
| CHANGE_12 | `CHANGE_12.md` | 照錄 |
| CHANGE_13 | `CHANGE_13.md` | 照錄 |
| CHANGE_14 | `CHANGE_14.md` | 照錄 |
| CHANGE_15 | `CHANGE_15.md` | 照錄 |
| CHANGE_16 | `CHANGE_16.md` | 照錄 |
| CHANGE_17 | `CHANGE_17.md` | 照錄 |
| CHANGE_18 | `CHANGE_18.md` | 照錄 |
| CHANGE_19 | `CHANGE_19.md` | 使用者在對話裡的兩句話照錄，加上 Claude 依同意的設計提案整理的範圍和收斂標準 |
| CHANGE_20 | `CHANGE_20.md` | 使用者在對話裡的話照錄，加上 Claude 依設計提案和確認的結果整理的範圍和收斂標準 |
| CHANGE_21 | `CHANGE_21.md` | 照錄 |
| CHANGE_22 | `CHANGE_22.md` | 使用者在對話裡的話照錄，加上 Claude 依分析和確認的結果整理的範圍和收斂標準 |
| CHANGE_23 | `CHANGE_23.md` | 使用者在對話裡的話照錄，加上依確認的結果整理的範圍和收斂標準 |
| CHANGE_24 | `CHANGE_24.md` | 照錄 |
| CHANGE_25 | `CHANGE_25.md` | 使用者的話照錄，加上 Claude 依確認的示意圖整理的範圍和收斂標準 |

CHANGE_01～05 現在只剩間接的紀錄：`SPEC.md` 開頭每份 CHANGE 的一行摘要、git log 的 commit 訊息（`git log --oneline` 裡的「CHANGE_0N phase…」）、`tools/STATUS.md` 第 1 節的進度表。CHANGE_02 的 phase 6、7 在 STATUS 標為「無法判斷」，就是因為沒有原文。如果還留著原文，放進這個資料夾，檔名用 `CHANGE_0N.md`。
