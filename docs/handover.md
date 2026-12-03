# 交接文檔

給下一個接手者的完整現況說明。先讀這篇，再按需讀 architecture / development / testing / deployment。

## 1. 這個專案是什麼、做到哪了

一個 **YouTube 影片/播放清單下載器**。交付形式：一個自包含 folder，整包搬到無 Claude 的 Xubuntu 26.04 伺服器上，跑 `./install.sh` 裝好，之後 `./download.sh "<url>"` 就能下載單一影片或遍歷播放清單。結果存子資料夾，純文字 report 隨時查。

**目前狀態**：功能完成、已驗證。63 項 stub 測試 + 單一影片/播放清單兩個真實 smoke test 全通過。

## 2. 關鍵決策（都是刻意的，接手前先理解）

| 決策 | 理由 |
|---|---|
| **bash + yt-dlp，不包 Python/Node 一層** | 純下載零額外依賴，最抗伺服器環境變動。 |
| **yt-dlp 用 `yt-dlp_linux` 自含式 binary** | 官方 `yt-dlp` 資產其實是 Python zipapp（需系統 Python）；`yt-dlp_linux` 內建 Python，免 sudo。 |
| **只下載不轉檔（`-f b`）** | 使用者明確定義。代價：單檔格式上限通常只有 **360p**（高解析度都是 DASH 分離檔、需 ffmpeg 合併）。 |
| **yt-dlp 2026 需要 JS runtime → 裝 node** | yt-dlp 2026 抓 YouTube 需要 JS runtime（deno 預設、node 需 `--js-runtimes node`）。選 node 因為 apt 一條命令最簡單。 |
| **播放清單「逐個下載」而非讓 yt-dlp 一次跑** | 為了「逐筆 report」與「失敗不中斷」。代價：`%(playlist_index)s` 逐個下載時是 `NA`，改用 bash 迴圈計數編檔名。 |
| **純文字 report（第 1 行摘要 + append 歷史）** | 使用者選「純文字檔」。摘要每 10 筆才重寫（避免 O(N²)）。 |
| **非 git repo** | 交付物是純 folder、伺服器無 git。代價：無版本歷史；改動請自行備份。 |
| **測試用 stub yt-dlp** | 不用真實網路就能測邏輯。代價：stub 是「模擬」yt-dlp，測不到真實行為（見 §4）。 |

## 3. Docker staging 抓出的 4 個真 bug（stub 測不到，都已修）

這是本專案最有價值的教訓：**stub 測試只證明「邏輯對」，只有對真實 yt-dlp 跑過才證明「真的能用」**。

| # | bug | 觸發 | 修法 |
|---|---|---|---|
| 1 | install.sh 抓的 `yt-dlp` 是 Python zipapp | 容器無 Python → `--version` 失敗 | 改抓 `yt-dlp_linux` |
| 2 | `--print "%(url)s"` 對單一影片回傳 `NA` | 單一影片下載失敗 | 改 `%(webpage_url)s` |
| 3 | yt-dlp 2026 需要 JS runtime | `-f b` 回「format not available」 | install.sh 裝 nodejs + `--js-runtimes node` |
| 4 | `%(playlist_index)s` 逐個下載回傳 `NA` | 播放清單檔名變 `NA - 01` | 改用 bash 迴圈計數 `001`/`002` |

## 4. 已知限制（現階段沒做、接手可能要面對的）

- **畫質上限 360p**：不轉檔的代價。要更高畫質 → 裝 ffmpeg + `-f bv*+ba/b`（但這就變成「合併」了）。
- **無磁碟空間檢查**：大播放清單可能塞滿磁碟。建議加「下載前檢查剩餘空間」。
- **yt-dlp 不能自更新**：`yt-dlp_linux` 是自含式 binary、`-U` 無效。更新 = 刪 `bin/yt-dlp` 重跑 `install.sh`（YouTube 改版偶爾會讓舊 yt-dlp 失效）。
- **report.log 無限增長**：每筆一行、很小，長期可加 logrotate。
- **install.sh 裝 node 需 sudo**：第一次安裝要 root/sudo（裝 nodejs），之後 download.sh 不用。
- **非 git repo**：無版本控制、無 commit 歷史。

## 5. 接下來可做的事（TODO / 選做）

1. 加磁碟空間檢查（下載前 `df` 判斷）。
2. 可選加 ffmpeg 解鎖高畫質合併（需重新與使用者確認，因為與「不轉檔」衝突）。
3. 把部署流程自動化（見 deployment.md）。
4. 若改成 git repo，把 `.dockerignore` 裡的產物目錄也加進 `.gitignore`。

## 6. 接手建議的順序

1. 先讀這篇 + `architecture.md`（理解元件與流程）。
2. 看 `download.sh` 的註解（關鍵處都有中文註解）。
3. 讀 `testing.md` 學怎麼跑測試、怎麼驗證改動。
4. 要改程式的話，照 `development.md` 的 TDD 流程，改完務必**重跑 Docker staging + smoke test**（§3 的教訓：stub 綠不代表真能用）。

## 7. 兩個最容易踩的 bash 陷阱（寫 code 時注意）

- **變數緊鄰中文標點**：`"$VAR，"` 會被 bash 把後面的多位元組位元組也吃進變數名 → `unbound variable`。一律用 `${VAR}`。
- **`set -e` + 命令替換**：`out="$(可能失敗的指令)"` 若指令失敗，`set -e` 會在 `rc=$?` 之前就中止整支腳本。要用 `if out="$(...)"; then rc=0; else rc=$?; fi` 包住。
