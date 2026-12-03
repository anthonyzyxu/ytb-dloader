# YouTube Downloader 實作計畫

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 建立一個可丟到無 Claude 的 Xubuntu 26.04 伺服器上的自包含 folder，用 `./install.sh` 裝環境、`./download.sh "<url>"` 下載單一影片或遍歷播放清單，結果存子資料夾，純文字 report 隨時可查。

**Architecture:** 兩個 bash 腳本 + 一個被兩者 source 的 report 函式庫。`install.sh` 抓官方 yt-dlp standalone binary 並初始化目錄與 report；`download.sh` 用 yt-dlp 的 `--flat-playlist` 把任意 URL 攤平成影片列表，統一用一個迴圈逐個下載（單一影片＝列表長度 1），每下載一筆就更新 report。不做合併/轉檔（`-f best` 取單檔）。

**Tech Stack:** bash（`#!/usr/bin/env bash`）、yt-dlp（standalone binary）、curl（安裝用）。無 Python/Node/jq 依賴。

**Spec:** 設計已由使用者於 2026-12-02 口頭核准（交付形式＝folder 打包上伺服器；`install.sh`→`download.sh <url>`→下到子資料夾→純文字 report 可查；只下載不轉檔）。以本計畫「Global Constraints」與各任務決定為準。

## Global Constraints

- 交付物是「folder 整包搬到伺服器」，伺服器跑 Xubuntu 26.04、無 Claude、僅下載。
- 只下載，**不做合併/轉檔/改格式/抽音軌**；下載格式固定 `-f best`（單檔、含音軌的最佳畫質，不觸發 ffmpeg）。
- 腳本語言 bash，不引進額外 runtime 依賴（jq/python/node 都不用）。
- 所有路徑以腳本所在目錄為基準（`SCRIPT_DIR`），不能假設 cwd。
- report 是單一純文字檔 `report/report.log`：第 1 行是即時摘要，之後每下載一筆 append 一行。
- 本專案不是 git repo，所有「commit」步驟省略，改以「驗證」步驟收尾。
- 錯誤/提示訊息、report 欄位用繁體中文。

## Review Focus

以下是 spec 沒明寫、但最可能讓使用者踩雷的輸入/失敗情境，每個都掛到對應任務的測試：

1. **無效/私有/已刪除/年齡限制的 URL**：攤平後 0 個項目，或下載失敗。期望：印出清楚錯誤、退出碼非 0、不崩潰。→ Task 3 測試。
2. **播放清單標題含路徑不安全字元（`/ : * ? " < > |` 或 CJK/空白）**：子資料夾名若不清潔會弄壞 `-o` 樣板。期望：`sanitize` 後安全建夾。→ Task 3 測試。
3. **同一 URL 重跑（冪等）**：已下載的檔案要判 SKIP，不重下、不報錯。→ Task 3 測試。
4. **播放清單中途有一項失敗**：迴圈要繼續下一項、記 FAIL、最後退出碼非 0。→ Task 3 測試。
5. **缺 URL 參數 / URL 含空白或 shell 特殊字元**：缺參數印 usage 並退出非 0；含空白的 URL（已引號包裹）正常處理。→ Task 3 測試。
6. **安裝時網路/DNS 失敗**：`install.sh` 抓不到官方 binary 要退回 `apt-get`，兩者都失敗要印清楚錯誤並退出非 0。→ Task 2 測試。

---

### Task 1: `lib/report.sh`（report 函式庫）

**Files:**
- Create: `lib/report.sh`
- Create: `tests/lib.sh`（assert 小工具，供所有測試 source）
- Test: `tests/test_report.sh`

**Interfaces:**
- Produces（後續任務 source `lib/report.sh` 使用）:
  - `report_init <logfile>` — 若檔案不存在或為空，建立父目錄並寫入初始摘要行。
  - `report_append <logfile> <status> <title> <path>` — append 一筆歷史行，時間戳由函式內部產生。
  - `report_set_summary <logfile> <summary>` — 重寫第 1 行為 `<summary> | 最後更新 <ts>`，保留第 2 行起的歷史（temp 檔 + `mv` 原子更新）。
  - 格式常數：
    - 摘要行：`狀態: 已下載 {done} / 總 {total}，失敗 {failed}，跳過 {skipped} | 最後更新 {YYYY-MM-DD HH:MM:SS}`
    - 歷史行：`[{YYYY-MM-DD HH:MM:SS}] {OK|FAIL|SKIP}  {title}  ->  {path}`

- [ ] **Step 1: 寫測試 `tests/lib.sh`（assert 工具）與 `tests/test_report.sh`**

`tests/lib.sh` 提供：`assert_eq <actual> <expected> <msg>`、`assert_contains <haystack> <needle> <msg>`、`assert_file_exists <path>`，失敗印 `FAIL: <msg>` 並 `exit 1`。

`tests/test_report.sh` 在 `mktemp -d` 暫存目錄跑，source `lib/report.sh` 與 `tests/lib.sh`，驗證：
- `report_init "$TMP/r.log"` 後檔案存在、第 1 行含 `狀態:` 與 `最後更新`。
- 對不存在檔 `report_init` 不報錯（會 `mkdir -p` 父目錄）。
- `report_append "$TMP/r.log" OK "標題 A" "/tmp/a.mp4"` 後，歷史行數 +1，該行含 `[`、`OK`、`標題 A`、`->`、`/tmp/a.mp4`。
- 連 append 3 筆後 `report_set_summary "$TMP/r.log" "狀態: 已下載 2 / 總 3，失敗 0，跳過 1"`，第 1 行變含 `已下載 2` 與 `最後更新`，且歷史 3 行仍在（`wc -l` == 4）。

- [ ] **Step 2: 跑測試確認失敗**

Run: `bash tests/test_report.sh`
Expected: FAIL（`lib/report.sh` 不存在 / 函式未定義）。

- [ ] **Step 3: 實作 `lib/report.sh`**

`set -euo pipefail`。三個函式如 Interfaces 所述。`report_append` 用 `date '+%Y-%m-%d %H:%M:%S'`。`report_set_summary` 用：
```bash
{ printf '%s\n' "$summary | 最後更新 $(date '+%Y-%m-%d %H:%M:%S')"; tail -n +2 "$logfile"; } > "$logfile.tmp.$$" && mv "$logfile.tmp.$$" "$logfile"
```
（`tail -n +2` 保留既有歷史行，這是 signature 未決定、須給定的演算法。）

- [ ] **Step 4: 跑測試確認通過**

Run: `bash tests/test_report.sh`
Expected: PASS（印出全部 assert 通過，無 `FAIL:`）。

- [ ] **Step 5: 驗證收尾**（無 commit）

Run: `bash -n lib/report.sh`（語法檢查，無輸出＝通過）。

---

### Task 2: `install.sh`（安裝腳本）

**Files:**
- Create: `install.sh`
- Test: `tests/test_install.sh`

**Interfaces:**
- Consumes: `lib/report.sh` 的 `report_init`。
- Produces: 目錄 `bin/`、`downloads/`、`report/`；`bin/yt-dlp`（可執行、`--version` 可用）；`report/report.log`（含初始摘要行）。環境變數 seam：`YTDLP_URL`（預設官方 release 直鏈，測試可覆寫為 `file://` 本地檔）。

- [ ] **Step 1: 寫測試 `tests/test_install.sh`**

在 `mktemp -d` 暫存目錄複製 `install.sh` 與 `lib/report.sh`；建立一個假可執行檔 `$TMP/fake-ytdlp`（內容 `printf 'fake 1.0\n'`）。驗證：
- `YTDLP_URL="file://$TMP/fake-ytdlp" bash install.sh` 後：`bin/yt-dlp` 存在且可執行；`downloads/`、`report/` 存在；`report/report.log` 第 1 行含 `狀態:`。
- 再跑一次 install（冪等）：不報錯、`bin/yt-dlp` 仍在、report 不被重寫壞。
- 失敗路徑：`YTDLP_URL="file://$TMP/不存在" bash install.sh`（環境無 apt 備援時）→ 退出碼非 0、stderr 含錯誤訊息（對應 Review Focus #6）。

- [ ] **Step 2: 跑測試確認失敗**

Run: `bash tests/test_install.sh`
Expected: FAIL（`install.sh` 不存在）。

- [ ] **Step 3: 實作 `install.sh`**

`set -euo pipefail`。邏輯：
1. `SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"`；定義 `BIN_DIR`/`DL_DIR`/`REPORT_DIR`。
2. `mkdir -p` 三個目錄。
3. 若 `bin/yt-dlp` 已存在且 `--version` 成功 → 印「已安裝」跳過；否則 `curl -fL --retry 3 -o "$BIN_DIR/yt-dlp" "${YTDLP_URL:-https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp}"`，`chmod +x`，再 `"$BIN_DIR/yt-dlp" --version` 驗證。
4. curl/驗證失敗時，若 `command -v apt-get` 存在 → 試 `apt-get install -y yt-dlp`（需 root，失敗照記）。
5. 兩者都失敗 → 印繁體中文錯誤、`exit 1`。
6. source `lib/report.sh`；`report_init "$REPORT_DIR/report.log"`。

- [ ] **Step 4: 跑測試確認通過**

Run: `bash tests/test_install.sh`
Expected: PASS。

- [ ] **Step 5: 驗證收尾**（無 commit）

Run: `bash -n install.sh`（無輸出＝通過）。

---

### Task 3: `download.sh`（下載腳本）

**Files:**
- Create: `download.sh`
- Test: `tests/test_download.sh`

**Interfaces:**
- Consumes: `lib/report.sh` 的 `report_append`、`report_set_summary`；`bin/yt-dlp`（Task 2 產出）。
- Produces:
  - `ytdlp()` — 包裝呼叫：優先 `"$SCRIPT_DIR/bin/yt-dlp"`，否則 `command -v yt-dlp`。
  - `sanitize <str>` — 把 `/ : * ? " < > |` 與控制字元替換成 `_`，回傳安全資料夾名。
  - 行為：`download.sh "<url>"`；缺參數印 usage 退出非 0；單一影片→`downloads/`；播放清單→`downloads/<清單名>/`；每筆寫 report；有任一 FAIL 時退出碼 1，否則 0。

- [ ] **Step 1: 寫測試 `tests/test_download.sh`（含 stub yt-dlp）**

測試建立一個假 `bin/yt-dlp`（可執行）模擬兩種呼叫形狀：
- `--flat-playlist --print "%(url)s" <url>`：url 含 `playlist` → 印 3 行 `https://x/v1..v3`；否則印 1 行。`--print "%(playlist_title)s"` → 印清單標題（測試用「我的清單」或「A/B:C」測 sanitize）。
- 下載呼叫（含 `-f best` 與 `-o <tpl>`）：解析 `-o` 取目標目錄，`mkdir -p` 並 `touch` 一個以標題命名的假檔，且對 `--print after_move:` 印 `標題<TAB>路徑` 一行；若檔案已存在則印 `has already been downloaded` 到 stderr 且不印 meta 行、exit 0；url 為 `v2` 時印錯誤並 exit 1。

驗證（分別跑、分別 assert）：
- 單一 URL → `downloads/` 下 1 個檔案，report 有 1 筆 OK、摘要 `已下載 1 / 總 1`。
- 播放清單 URL → `downloads/我的清單/` 下 3 檔，report 3 筆、摘要 `已下載 3 / 總 3`。
- 播放清單中途 v2 失敗 → 退出碼 1、report 含 1 筆 FAIL、摘要 `失敗 1`（Review Focus #4）。
- 單一 URL 重跑 → 第 2 次 report 記 SKIP、摘要 `跳過 1`（Review Focus #3）。
- 缺參數 → 印 usage、退出非 0（Review Focus #5）。
- URL 含空白（如 `https://x/video 含空白`，已引號包裹）→ 正常當單一影片處理、1 檔（Review Focus #5）。
- 無效 URL（stub 印 0 行）→ 印「無可下載項目」、退出碼 1（Review Focus #1）。
- 清單標題 `A/B:C` → 子資料夾名被 sanitize 為 `A_B_C`（Review Focus #2）。

- [ ] **Step 2: 跑測試確認失敗**

Run: `bash tests/test_download.sh`
Expected: FAIL（`download.sh` 不存在）。

- [ ] **Step 3: 實作 `download.sh`**

`set -euo pipefail`；`SCRIPT_DIR`；source `lib/report.sh`；定義 `DL_DIR`、`LOG="$SCRIPT_DIR/report/report.log"`、`ytdlp()`、`sanitize()`。
主流程：
1. `[[ $# -ge 1 ]]` 否則 usage→exit 2。`URL="$1"`。
2. `mapfile -t URLS < <(ytdlp --flat-playlist --print "%(url)s" "$URL")`；`TOTAL=${#URLS[@]}`；`TOTAL==0` → 印「無可下載項目」exit 1（Review Focus #1）。
3. `TOTAL==1` → `OUT_TMPL="$DL_DIR/%(title)s [%(id)s].%(ext)s"`；否則 `TITLE="$(ytdlp --flat-playlist --print "%(playlist_title)s" "$URL" | head -n1)"`，`OUTDIR="$DL_DIR/$(sanitize "$TITLE")"`、`mkdir -p`、`OUT_TMPL="$OUTDIR/%(playlist_index)03d - %(title)s [%(id)s].%(ext)s"`。
4. 迴圈每筆：
```bash
out="$(ytdlp -q --no-warnings -f best --no-overwrites --continue --no-mtime \
        --print after_move:"%(title)s\t%(filepath)s" -o "$OUT_TMPL" "$u" 2>&1)"; rc=$?
```
   - `rc==0` 且 `out` 含 `<TAB>` → OK，拆出 title/path。
   - `rc==0` 且 `out` 含 `already been downloaded` → SKIP，title 用 URL、path 用 `-`。
   - `rc!=0` → FAIL，title 用 URL、path 用 `-`。
   每筆 `report_append "$LOG" "$status" "$title" "$path"` 後 `report_set_summary "$LOG" "狀態: 已下載 $done / 總 $TOTAL，失敗 $failed，跳過 $skipped"`。
5. 結束 `exit $(( failed > 0 ? 1 : 0 ))`。

- [ ] **Step 4: 跑測試確認通過**

Run: `bash tests/test_download.sh`
Expected: PASS。

- [ ] **Step 5: 驗證收尾**（無 commit）

Run: `bash -n download.sh`（無輸出＝通過）。

---

### Task 4: `README.md` + 整合驗證

**Files:**
- Create: `README.md`
- Test: `tests/test_integration.sh`

**Interfaces:**
- Consumes: Task 1–3 的完整產物。

- [ ] **Step 1: 寫整合測試 `tests/test_integration.sh`**

在 `mktemp -d` 複製整個專案（含 `install.sh`、`download.sh`、`lib/`、stub `bin/yt-dlp`），依序跑 `install.sh`（`YTDLP_URL=file://...`）→ `download.sh <單一>` → `download.sh <playlist>`，assert：目錄齊全、report 摘要數字正確、退出碼 0。目的：證明三個任務組裝後端到端可用。

- [ ] **Step 2: 跑測試確認失敗**

Run: `bash tests/test_integration.sh`
Expected: FAIL 或無法跑（`README.md`/整合邏輯尚未就緒的銜接處會先暴露）。

- [ ] **Step 3: 寫 `README.md`**

內容（繁體中文）：用途；需求（Xubuntu 26.04、網路、curl；apt 備援需 sudo）；安裝 `./install.sh`；使用 `./download.sh "<url>"`（單一/播放清單各一例）；下載位置說明；report 怎麼看（`cat report/report.log`、`tail -f report/report.log`）；限制（不轉檔、`-f best` 單檔畫質上限、watch URL 帶 `&list=` 會當播放清單、重跑會 SKIP 已下載）。

- [ ] **Step 4: 跑測試確認通過**

Run: `bash tests/test_integration.sh`
Expected: PASS。

- [ ] **Step 5: 手動 smoke 驗證**（需網路，人工執行一次）

用一個真實 YouTube 影片 URL 與一個真實播放清單 URL 各跑一次 `./download.sh`，確認 `downloads/` 出現檔案、`report/report.log` 有對應記錄；並確認 `ytdlp --print after_move:` 的 WHEN 關鍵字在已安裝版本可用（若該版本用詞不同，依 `yt-dlp --help` 更正後重跑 Task 3 測試）。
