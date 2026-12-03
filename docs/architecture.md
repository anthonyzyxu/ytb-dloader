# 技術架構

## 1. 元件

| 檔案 | 角色 | 說明 |
|---|---|---|
| `install.sh` | 安裝腳本 | 下載 `yt-dlp_linux`（自含式）到 `bin/`、確保 JS runtime（node）、建 `downloads/` `report/`、初始化 report。 |
| `download.sh` | 主入口 | 吃一個 URL，自動判別單一影片/播放清單，逐個下載，逐筆寫 report。 |
| `lib/report.sh` | 函式庫 | 被上面兩個 `source`。提供 `report_init` / `report_append` / `report_set_summary`。 |
| `README.md` | 使用者文件 | 出貨的一部分，給伺服器操作者看。 |
| `tests/` `Dockerfile` | 開發/測試 | 見 testing.md 與 development.md。 |

## 2. 下載流程（download.sh）

```
輸入 URL
   │
   ▼
【攤平】yt-dlp --flat-playlist --js-runtimes node --print "%(webpage_url)s" <url>
   │   單一影片 → 1 行；播放清單 → N 行（每行一個影片的 canonical URL）
   ▼
【判別】TOTAL = 行數
   │   TOTAL==1 → OUTDIR = downloads/
   │   TOTAL>1  → 取 %(playlist_title)s → sanitize → OUTDIR = downloads/<清單名>/
   ▼
【迴圈】idx=1..N，逐個：
   │   建 -o 樣板：單一 → "標題 [id].ext"；清單 → "<idx 3 位補零> - 標題 [id].ext"
   │   呼叫：yt-dlp -q --no-warnings -f b --no-overwrites --continue --no-mtime \
   │         --js-runtimes node \
   │         --print $'after_move:%(title)s\t%(filepath)s' -o <樣板> <該影片 URL>
   │   ├─ rc==0 且 out 含 tab → OK（拆出 title / path）
   │   ├─ rc==0 且 out 無 tab → SKIP（檔案已存在、被 --no-overwrites 跳過）
   │   └─ rc!=0                → FAIL（印錯誤到終端）
   │   每筆：report_append（歷史）+ 節流 report_set_summary（每 10 筆或最後一筆）
   ▼
【退出碼】有任一 FAIL → 1；否則 0
```

### 關鍵 flag 解釋

- `-f b`：只取「單檔（影音合體）」最佳畫質，**不觸發合併**。多數影片上限 360p。
- `--js-runtimes node`：yt-dlp 2026 抓 YouTube 需要 JS runtime（我們裝 node）。
- `--no-overwrites`：檔案已存在就跳過（→ 用來判 SKIP、支援冪等重跑）。
- `--print after_move:"%(title)s\t%(filepath)s"`：下載完成、檔案落地後，印 `標題<TAB>路徑`。這是逐筆 report 標題/路徑的來源。
- `%(webpage_url)s`（非 `%(url)s`）：攤平清單時，`%(url)s` 對單一影片回傳 `NA`，`webpage_url` 才是可靠的 canonical URL。

## 3. report 格式（`report/report.log`）

```
第 1 行（摘要）：狀態: 已下載 X / 總 Y，失敗 Z，跳過 W | 最後更新 <ts>
第 2 行起（歷史）：[<ts>] OK|FAIL|SKIP  標題  ->  路徑
```

- 摘要行由 `report_set_summary` 重寫（保留歷史行），每 10 筆或結束時刷新，避免 O(N²)。
- 歷史行由 `report_append` append；標題/路徑內的換行、tab、`\r` 會被換成空白，確保一筆一行。

## 4. install.sh 流程

```
1. mkdir -p bin/ downloads/ report/
2. 若 bin/yt-dlp 已存在且 --version 可用 → 跳過；否則：
     curl -fL 下載 yt-dlp_linux（YTDLP_URL 可覆寫）→ chmod +x → --version 驗證
     （失敗且 apt 存在 → 退 apt-get install yt-dlp；再失敗 → 報錯 exit 1）
3. 若無 node/deno → apt-get install nodejs（需 root/sudo）
4. source lib/report.sh；report_init report/report.log
```

## 5. 目錄產物（執行時才產生）

```
bin/yt-dlp            # 自含式 yt-dlp binary（install.sh 抓下來的）
downloads/            # 下載結果（播放清單再分一層子資料夾）
report/report.log     # 純文字 report
```

## 6. 設計取捨（詳見 handover.md §2）

核心矛盾是「**只下載不轉檔**」vs「**畫質**」：不轉檔 → `-f b` 單檔 → 360p 上限。這是使用者明確的選擇，非 bug。
