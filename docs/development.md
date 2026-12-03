# 開發流程

## 1. 開發環境

- 本機：macOS（作者用 Homebrew + Docker Desktop）。
- Staging：Docker 跑 `ubuntu:26.04` 容器（= Xubuntu 26.04 的基底，工具是純 CLI、用不到 Xfce）。
- 生產：Xubuntu 26.04 伺服器，直接跑腳本、**不裝 Docker**。

## 2. 改程式的基本原則（TDD）

這個專案全程用 test-driven development。規矩：

1. **先寫會失敗的測試**（RED），跑給它看確實失敗。
2. 寫最小實作讓它過（GREEN）。
3. 重跑確認綠。

> 鐵律：沒先看到測試失敗，就不寫實作。因為 stub 測試是「模擬」yt-dlp，很多真 bug 只有跑真實 yt-dlp 才會現形（見 testing.md）。

## 3. 本地跑測試

```bash
bash tests/test_report.sh       # 17 項
bash tests/test_install.sh      # 10 項
bash tests/test_download.sh     # 28 項
bash tests/test_integration.sh  # 8 項
# 或一次全跑：
for t in tests/test_report.sh tests/test_install.sh tests/test_download.sh tests/test_integration.sh; do bash "$t"; done
```

全部是純 bash、不需網路（用 stub yt-dlp）。

## 4. Docker staging（改完必做）

```bash
docker build -t ytdl-staging .            # 建 image，同時在容器內跑 63 項測試 + 真 install.sh
docker run --rm ytdl-staging bash tests/smoke.sh "<一個真實影片或播放清單 URL>"
```

`docker build` 會驗證：① 目標 bash 相容性（63 測試）② install.sh 真抓 yt-dlp_linux。
`smoke.sh` 會：清空、真下載、檢查 report 有真實標題/路徑（非 `-> -`）、印 PASS/FAIL。

**改動 download.sh / install.sh / report.sh 後，一定要重跑這兩個**。stub 綠不代表真能用。

## 5. 檔案在哪、改哪個

| 要改什麼 | 改哪 | 對應測試 |
|---|---|---|
| report 行為 | `lib/report.sh` | `tests/test_report.sh` |
| 安裝邏輯 | `install.sh` | `tests/test_install.sh` |
| 下載邏輯 | `download.sh` | `tests/test_download.sh` |
| 端到端 | （多檔） | `tests/test_integration.sh` |
| 真實驗證 | （不改） | `tests/smoke.sh` + Docker |

## 6. stub yt-dlp 的原理（很重要）

`tests/test_download.sh` 和 `test_integration.sh` 會產生一個**假的 `bin/yt-dlp`**，模擬 download.sh 會用到的兩種呼叫：
- `--flat-playlist --print "%(webpage_url)s"` → 依 URL 印 1 行（單一）或 N 行（播放清單）。
- 下載呼叫（含 `-o`）→ 在樣板的目錄建假檔、印 `標題<TAB>路徑`；檔案已存在就「跳過」；特定 URL 就「失敗」。

**改動 download.sh 的 yt-dlp flag 時，要同步檢查 stub 是否還匹配**（例如把 `%(url)s` 改成 `%(webpage_url)s` 時，stub 的比對字串也要改）。

## 7. 兩個 bash 陷阱（寫 code 必記）

- **變數緊鄰中文標點**：`"$VAR，"` 會把後面的多位元組位元組吃進變數名 → `unbound variable`。一律用 `${VAR}`。
- **`set -e` + 命令替換**：`out="$(可能失敗的指令)"` 失敗時，`set -e` 會在 `rc=$?` 前就中止。用 `if out="$(...)"; then rc=0; else rc=$?; fi`。

## 8. git

專案已進 git（branch `main`）。`.gitignore` 排除執行時產生的 `bin/` `downloads/` `report/` 與 `*.part`。改完記得 commit。
