# CHANGE_19 參考 2026 得獎 App 的互動介面（第一版）：最終報告

- 日期：2026-12-08
- 範圍：照使用者同意的設計提案（https://claude.ai/artifact/6qpF1F5sVfXMxZ3RCTf5vg ）做第一版，整理在 `tools/changes/CHANGE_19.md`。
  - §0 存原文和整理的範圍。
  - §1 實體按鈕。
  - §2 今天的輪替環。
  - §3 訓練畫面目前這組的重量轉盤。
  - §4 完成畫面新紀錄的手繪圈。
  - §5 統計的主項進步大圖。
  - 每一節各自 commit，都是建置成功、全部測試（單元＋UI）通過後才 commit。CLAUDE.md 的執行規則 1～7 照常適用（這次沒有資料遷移，資料模型和備份格式都沒有改）。
- 參考的得獎 App：(Not Boring) Camera（2026 App Store Awards 年度 iPhone App）、Moonlitt（2026 Apple Design Awards 互動）、Tide Guide（設計大獎視覺）、grug（設計大獎趣味）、Guitar Wiz（設計大獎無障礙）。
- 結果摘要：**五節都完成，收斂標準全部通過，沒有觸發規則 3。** 首頁照舊一個畫面放得下（沒有訓練時本週卡底部離分頁列 92.2 pt、有進行中的訓練時離附屬列 210.5 pt）。§3 的「目前這組」讓一個舊的 UI 測試要調整（鍵盤收起的測試點的位置，第 3 節）；§4 的手繪圈在截圖上碰到旁邊的字，間距在 §5 的 commit 調開。
- 驗證環境：Xcode 27.2，iPhone 17 Pro 模擬器（iOS 26.5），測試一律 `-parallel-testing-enabled NO`。最後的全部測試和截圖在乾淨安裝後用 seed＋示範訓練（`-demoData`），空資料（`-emptyData`）放在最後。
- 文件：
  - `tools/changes/CHANGE_19.md`（原文和整理的範圍）、`tools/changes/README.md`
  - `SPEC.md`（開頭摘要、共用元件的實體按鈕、觸覺、今天的「下一次」卡和本週卡、訓練中畫面的目前這組、完成訓練的新紀錄、主題的 accentLip、統計的主項進步、開發用參數）
  - `tools/STATUS.md`
  - `CLAUDE.md`（共用的做法加上實體按鈕、輪替環、重量轉盤）
  - `tools/CHANGE_13_REPORT.md`（「下一次」卡整張是按鈕、本週卡的膠囊）：粗體註記
  - 這份報告

---

## 1. 收斂標準的結果

### 建置與測試
| 項目 | 結果 | 驗證方式 |
|---|---|---|
| G1 Debug、Release 0 error 0 warning | **通過** | 最後的程式（`b133e2a`）clean build 三種：Debug（含單元測試和 UI 測試 target，`build-for-testing`）、Release 模擬器、Release 實機（`CODE_SIGNING_ALLOWED=NO`），`grep -c 'error:'`、`grep -c 'warning:'` 都是 0。 |
| G2 全部測試通過 | **通過** | 最後的程式乾淨安裝後跑全部測試：**359 個全部通過**、0 失敗。單元測試 310（48 檔）＋UI 測試 49（21 檔＋共用）。CHANGE_18 結束時 345 個：單元新增 11（`ThemeTests` 1、`RotationRingTests` 3、`WeightDialTests` 5、`HandDrawnCircleTests` 2），UI 新增 3（`RotationRingUITests`、`CurrentSetPanelUITests`、`MainLiftChartUITests` 各 1）。每一節 commit 前的全部測試：§1 346、§2 350、§3 356（第一次 355 通過、1 個舊測試失敗，調整後重跑全部通過，見第 3 節）、§4 358、§5 359。 |

G2 的新測試：

| 規格要求 | 測試 | 結果 |
|---|---|---|
| 唇邊的顏色是主題 token，每個主題都有、比強調色暗 | `ThemeTests.accentLipIsADarkerAccentInEveryTheme`：六個主題的 accentLip 比強調色暗（亮度差至少 0.15）、和頁面和卡片的底色不同、和卡片的對比度至少 1.3:1、每個色版都是強調色的 62%（石墨橙 #9E5626）。`everyThemeHasEveryToken` 的 token 數從 12 改成 13 | 通過 |
| 輪替環的狀態（練過、下一次、之後）和預覽的資料與訓練狀態一致 | `RotationRingTests`：`nodesFollowTheRotationAndTheTrainingStatus`（四個日型依輪替順序、標記和 `WeekCard.rotation` 一樣；預覽「傳統硬舉・熟悉日」「肩推」「傳統硬舉」「臥推」——從來沒有完成組的 ME 主項是熟悉日、DE 不另外處理、做過的不是；每個日型的下次主項和建立菜單 `PlanRanking.suggestedMain`、訓練狀態的輪替列同一個動作）、`familiarizationEndsOnceTheMainHasACompletedSet`（主項有了完成組之後不再是熟悉日；新的一輪環上沒有練過的）、`progressAndPosition`（弧 0、¼、½、¾，「這一輪第 4 / 4 個」，沒有候選「—」）。UI：`RotationRingUITests`（示範資料的下一次是 ME 下肢；點 DE 上肢出現「預覽 DE 上肢 下次 借力推舉」、那個日型是選取的狀態；再點一次收起；點 ME 上肢預覽肩推，點「下一次」收起；「開始」照舊打開建立菜單） | 通過 |
| 轉盤的值（一格、不小於 0）和完成這組與打勾的結果相同 | `WeightDialTests`：`dragDistanceBecomesSteps`（往左拖是加重、過半格才算一格）、`valuesSnapToTheStepAndStayInRange`（50 → 52.5、42.6 走一格先對齊成 45、沒走不改、不小於 0、可以記負數的到 −5、1 kg 和 5 lb 一格）、`ticksAroundTheValue`（刻度和長刻度、接近 0 不畫負的）、`repsStayBetweenOneAndNinetyNine`、`completingFromThePanelRecordsTheSameSetAsTypingAndChecking`（SwiftData：用轉盤往左拖兩格到 55、次數加到 5，再用 `WorkoutService.complete` 完成；另一個訓練在表格輸入 55 和 5 再打勾；兩組記下的值完全相同）。UI：`CurrentSetPanelUITests`（示範訓練的臥推：拖曳轉盤加重、＋ 剛好一格 2.5 kg、次數 +1；「完成第 1 組」之後表格的第 1 組是「已完成」、重量欄是轉盤的值、目前這組換成第 2 組） | 通過 |
| 首頁兩種狀態放得下 | `TodayLayoutUITests` 兩個：沒有訓練時本週卡底部離分頁列 92.2 pt、有進行中的訓練時離附屬列 210.5 pt（CHANGE_18 是 169.5、135.5 pt：多了輪替環、少了四個膠囊；進行中的卡片沒有環） | 通過 |
| 新紀錄的手繪圈 | `HandDrawnCircleTests`：一筆畫 73 個點、起點和終點不重合（繞超過一圈）、大致貼著數字的外框（不超出 30%）、每次畫出來都一樣。UI：`NewRecordUITests`（照舊：完成畫面最上方的「新紀錄」、標籤念出「估算 1RM 220 kg」和「之前」；截圖 V4） | 通過 |
| 主項進步的大圖 | `MainLiftChartUITests`：統計有大圖；換一個主項，圖的標籤跟著換；點圖的右邊浮出「11/30 那週・55 kg」這樣的數字，2 秒後消失 | 通過 |

### 程式碼檢查
| 項目 | 結果 | 驗證方式 |
|---|---|---|
| 顏色都是主題 token | **通過** | 新的顏色只有 `Theme.accentLip`（從強調色算出來，每個主題都有）；轉盤、輪替環、手繪圈、大圖只用既有的 token（accent、textPrimary、textSecondary、field、background、onAccent）和 `ChartEmphasis`。強調色只在按鈕（實體按鈕、＋−）、選取（主項的選擇、輪替環的「下一次」）、建議值和單一數列的圖表；新紀錄的圈是主要文字色。 |
| 共用的做法 | **通過** | 觸覺都是 `.sensoryFeedback`；完成一組只有 `WorkoutService.complete`；輪替環的標記是 `WeekCard.rotation`、下次主項和熟悉日來自訓練狀態（`PlanRanking.suggestedMain`、`Prescription.isFamiliarization`）；轉盤的一格是 `RoundingSteps`；圖表的選取是 `chartDateSelection`。 |
| DEBUG 參數都在 `#if DEBUG` 裡 | **通過** | 腳本列出 38 個 `UserDefaults.standard.<bool｜string｜integer｜double｜object>(forKey: "字面值")`，都在 `#if DEBUG` 區塊內。這次沒有新增參數。 |

### 畫面驗證（`tools/screens/change19/`）
| 項目 | 結果 | 截圖與說明 |
|---|---|---|
| V1 實體按鈕 | **通過** | `V1_plan_tactile.png`：建立菜單最下面的「開始訓練」是圓角方形、底下一條較深的唇邊。按下的樣子（下沉、唇邊收起）是動畫，截圖截不到，見第 6 節實機確認。 |
| V2 輪替環 | **通過** | `V2_today.png`：環上四個日型，「下一次」ME 下肢強調色、中間「下一次 ME 下肢 這一輪第 1 / 4 個」，下面「主項：前蹲舉・熟悉日」「2 個動作」和「開始」。`V2_today_ring_preview.png`：點 DE 上肢後的預覽「借力推舉」。`V2_today_active.png`：有進行中的訓練時是「進行中」和「繼續」，沒有環。 |
| V3 目前這組 | **通過** | `V3_workout_current_set.png`（灰字預填的 55 kg × 8）、`V3_workout_dialed.png`（拖曳和 ＋ 之後 67.5 kg × 9，表格的第 1 組同步）、`V3_workout_after_complete.png`（第 1 組打勾，目前這組換成第 2 組）。 |
| V4 新紀錄的手繪圈 | **通過** | `V4_finish_new_record.png`：「臥推・估算 1RM」、大字 220 外面一筆手繪的圈、「之前 93.5 kg」。 |
| V5 主項進步的大圖 | **通過** | `V5_stats.png`、`V5_stats_main_lift.png`：主項的選擇、大字的估算 1RM、近 12 週的折線和填滿；`V5_stats_main_lift_peek.png`：點圖浮出「11/30 那週・55 kg」。 |
| 歷程穩定性（每輪重跑） | **通過** | 紀錄、統計、動作庫第 1 層、分類清單（核心）各 0.5 秒連拍 5 張，遮掉最上面 200 px 比對都「全部相同」（`stability_pixel_compare.txt`）。統計多了大圖之後，捲到底部照樣穩定。 |
| 空資料 | 通過 | `E_today.png`（環上沒有練過的、「主項：—」「2 個動作」）、`E_plan.png`、`E_stats.png`（沒有主項的紀錄時沒有大圖，照舊寫「沒有標「主」的動作」）。 |

另外 `S_training_status.png`：訓練狀態浮窗照舊（輪替列的下次主項和環的預覽同一份資料）。

逐張看過：
- 沒有不該有的截斷或重疊。§4 的第一版圈碰到「kg」和上下的小字，§5 的 commit 調開後的截圖是 `V4_finish_new_record.png`。
- 顏色都是主題 token。
- 首頁一個畫面放得下。
- 截圖都是乾淨安裝＋示範資料，沒有真實資料。

---

## 2. 規格要求查的原因
這一輪沒有要查的問題。設計的參考來源（Apple Newsroom 2026 App Store Awards、2026 Apple Design Awards、Apple Developer 的得獎頁、9to5Mac）只用來決定方向，記在 `tools/changes/CHANGE_19.md`。

---

## 3. 改寫或刪除的舊測試
刪除的測試：沒有。

| 測試 | 改了什麼 | 原因 |
|---|---|---|
| `ThemeTests.everyThemeHasEveryToken` | token 數 12 → 13 | §1：多了 accentLip |
| `KeyboardUITests.testWorkoutBlankAreasDismiss` | 「組與組之間」改成打開第 2 組的鍵盤（以前是第 1 組）；「動作標題」改用下一張卡片（輔助引體向上），先捲到它 | §3：表格上面多了「目前這組」。打開第 1 組的鍵盤時第 2 組在鍵盤後面，點兩組之間會點到鍵盤；臥推的標題和組之間隔著那一塊，鍵盤打開時標題在畫面外。測的行為（點空白處、說明列、動作標題收起鍵盤）不變。§3 第一次全部測試時這個測試失敗（第 1 次修改後「動作標題」那一步又失敗，第 2 次修改後通過），沒有到規則 3 的 3 次 |

`TodayLayoutUITests` 沒有改：它用的 `nextCard` 現在是「開始」（或「繼續」）按鈕，不是整張卡；測的「本週卡整張在分頁列和附屬列上方」不受影響。

---

## 4. 自行決定的事項
**整體**

1. 範圍照設計提案，但不換掉原本的東西：轉盤加在表格上面，表格、打勾、鍵盤輸入照舊；大圖加在主項進步的列上面，列照舊。
   - 設計提案裡完整的休息畫面（大的倒數環）這一版沒有做：休息倒數照舊在訓練畫面最上面。
   - 玻璃材質不另外做：分頁列、工具列的按鈕、sheet 本來就是 iOS 26 系統的 Liquid Glass。
2. 數字的字型用系統的 rounded（設計提案裡的 Rubik 是網頁上的代替品）。

**§1 實體按鈕**

3. 唇邊的顏色是強調色每個色版乘上 0.62：每個主題自動有，不用另外挑色碼。
4. 灰底的主要按鈕（例如「從 JSON 匯入」）也有唇邊，用頁面的底色。
5. 按下時一下輕的 impact 觸覺：實體按鈕的手感。原本的觸覺（打勾、完成、換日型……）照舊。

**§2 輪替環**

6. 輪替環放在「下一次」卡裡（設計提案的位置），取代本週卡的四個膠囊。本週卡的點點日曆和提醒照舊。
7. 「下一次」卡不再是一個大按鈕：環上的日型是按鈕，按鈕裡不能再放按鈕。只有「開始」「繼續」會開始或打開訓練，無障礙標籤念出整張卡的內容。這推翻了 CHANGE_13 報告第 5 節第 3 條，舊報告加了註記。
8. 點「下一次」的日型不預覽（它的主項就在下面），會收起其他日型的預覽。
9. 有進行中的訓練時卡片沒有環（和以前一樣，不顯示下一次的建議）。

**§3 目前這組**

10. 一格用設定頁的進位（槓鈴 2.5 kg／5 lb，其他器材 1 kg／2.5 lb），不是固定 2.5 kg：啞鈴、Cable 的重量差 1 kg 也撥得到，和強度換算表、DE 建議重量同一個設定。
11. 只在重量型和輔助型的動作；自重、計時、跑步機照舊用表格。
12. 轉盤沒有甩動的慣性：放開就停在格子上。手指拖多遠就走多少格，比較好控制，慣性留給實機確認後再決定。
13. 第一次走一格時，不在格子上的值先對齊（42.6 → 45）；只碰到轉盤、沒走一格時不改。
14. 這個動作的組都做完時，捲到下一個動作（目前這組移過去）。

**§4 §5**

15. 手繪的圈是固定的一條曲線（不用亂數），每次都一樣，測試也測得到。
16. 大圖的 y 軸只畫格線、不寫數字：數字在大字和浮出的標籤裡，軸上的數字會被標籤蓋住。
17. 大圖的 y 軸只框住這個主項的範圍，填滿的下緣是範圍的底，不拉到 0；x 軸一律是完整的 12 週，沒練的週留空。

---

## 5. 未解決的事項
- 沒有。**沒有觸發規則 3**（`KeyboardUITests` 修了 2 次就通過，見第 3 節）。
- 這一版沒有做的設計提案內容（第 4 節第 1 條）（**CHANGE_20 補齊了設計提案的其他部分：「下一次」卡的主項和原因、建立菜單的按鈕和卡片、目前這組的圓點和「接下來」、休息畫面、完成畫面的版面**）：
  - 完整的休息畫面。**CHANGE_20 §4 做了（`RestScreen`）。**
  - 轉盤的甩動慣性。

  看實機的感覺再決定要不要做。
- CHANGE_11 留下的兩個 DEBUG 小問題照舊：
  - `-emptyData` 之後再用 `-demoData`，動作沒有輪替順序。
  - `-scrollToBottom 分類` 的最後一列在分頁列後面。

---

## 6. 實機確認清單
1. **實體按鈕**：按下去下沉、唇邊收起、放開彈回的手感，和那一下輕的震動會不會太多（「開始」「開始訓練」「完成第 N 組」「完成」）。
2. **輪替環**：在手機上好不好讀、四個日型好不好點；點其他日型看預覽、再點收起；首頁一個畫面放得下。
3. **重量轉盤**：
   - 在健身房單手撥的手感：一格 14 pt 會不會太密或太疏、每一格的震動。
   - 槓鈴 2.5 kg、啞鈴 1 kg 一格合不合用。
   - 要不要甩動的慣性。
   - 「完成第 N 組」和表格的打勾是不是一樣。
4. **新紀錄的圈**：畫出來的速度和樣子。
5. **主項進步的大圖**：好不好讀、換主項時從左到右畫出來的動畫、點圖看數字。
6. **整體**：這一版是不是你要的「漂亮一點」，接下來哪裡要再調（例如休息畫面）。

---

## 7. 截圖索引（`tools/screens/change19/`）
| 檔名 | 內容 | 標準 |
|---|---|---|
| `V1_plan_tactile.png` | 建立菜單的「開始訓練」實體按鈕 | V1 |
| `V2_today.png` | 今天：輪替環（下一次 ME 下肢）、主項熟悉日、2 個動作、開始 | V2 |
| `V2_today_ring_preview.png` | 點 DE 上肢的預覽「借力推舉」 | V2 |
| `V2_today_active.png` | 有進行中的訓練：「進行中」「繼續」，沒有環 | V2 |
| `V3_workout_current_set.png` | 訓練畫面目前這組（灰字預填） | V3 |
| `V3_workout_dialed.png` | 拖曳轉盤和 ＋ 之後（表格同步） | V3 |
| `V3_workout_after_complete.png` | 「完成第 1 組」之後，目前這組換成第 2 組 | V3 |
| `V4_finish_new_record.png` | 完成畫面的新紀錄和手繪圈 | V4 |
| `V5_stats.png`、`V5_stats_main_lift.png` | 統計的主項進步大圖 | V5 |
| `V5_stats_main_lift_peek.png` | 點圖浮出那一週的數字 | V5 |
| `S_training_status.png` | 訓練狀態浮窗 | §2 |
| `stability_<records｜stats｜library｜category>_1～5.png` | 捲到底部後每 0.5 秒連拍 | 歷程穩定性 |
| `stability_pixel_compare.txt` | 四組都「全部相同」 | 歷程穩定性 |
| `E_today.png`、`E_plan.png`、`E_stats.png` | 空資料的今天、建立菜單、統計 | 空狀態 |

V2 的預覽和有訓練時、V3、V4、V5 的大圖是 UI 測試（最後一次全部測試）的附件，其他是 `simctl io screenshot` 配合 DEBUG 參數。全部是乾淨安裝＋示範資料，空資料在最後。

---

## 8. commit 列表
```
6e767d4 CHANGE_19 §0: save the request and the agreed scope
4782281 CHANGE_19 §1: tactile primary buttons
6d9a149 CHANGE_19 §2: a rotation ring on the Today card
422d6d4 CHANGE_19 §3: a weight dial for the current set
7aa4ced CHANGE_19 §4: a hand-drawn circle around a new record
b133e2a CHANGE_19 §5: a large main-lift chart on the stats tab
（這份報告、SPEC、STATUS、CLAUDE.md 和截圖的 commit）CHANGE_19: report, SPEC and STATUS updates, verification screenshots
```

