# 測試策略

三層測試，各抓不同東西。核心心法：**stub 測試證明「邏輯對」，只有對真實 yt-dlp 跑過才證明「真的能用」。**

## 第 1 層：stub 測試（63 項，本地、不需網路）

| 檔案 | 項數 | 測什麼 |
|---|---|---|
| `tests/test_report.sh` | 17 | report 函式庫：init/append/set_summary、換行/tab 消毒、不存在檔防護。 |
| `tests/test_install.sh` | 10 | install.sh：用假 binary 走 `YTDLP_URL=file://`，測安裝、冪等、失敗路徑。 |
| `tests/test_download.sh` | 28 | download.sh：單一/播放清單/失敗/SKIP/缺參數/sanitize/無項目/含空白 URL。 |
| `tests/test_integration.sh` | 8 | 端到端：install → download 單一 → download 清單 → report 摘要/歷史。 |

共用工具：`tests/lib.sh`（assert 函式）、`tests/stub yt-dlp`（假 binary，內嵌在 test 腳本裡）。

```bash
for t in tests/test_*.sh; do bash "$t"; done
```

**侷限**：stub 是「模擬」yt-dlp 行為。如果真實 yt-dlp 的行為跟 stub 假設不同（例如 `%(url)s` 其實回傳 `NA`），stub 測試照樣綠、但真環境會炸。所以 stub 綠 ≠ 能上線。

## 第 2 層：Docker build（staging，需網路）

```bash
docker build -t ytdl-staging .
```

`Dockerfile` 在 `ubuntu:26.04` 容器內做兩件事：
1. 跑 63 項 stub 測試 → 驗證**目標 bash 相容性**（本機 macOS bash ≠ 伺服器 bash 5.x）。
2. 跑真 `./install.sh` → 驗證真抓 `yt-dlp_linux` + `--version`。

抓的是：**環境差異**（bash 版本、locale、curl、缺 Python/JS runtime 等）。

## 第 3 層：smoke test（真影片/真清單，需網路）

```bash
docker run --rm ytdl-staging bash tests/smoke.sh "<真實 URL>"
```

`smoke.sh` 會：清空 `downloads/` `report/` → `install.sh` → `download.sh` → 檢查 report 有真實標題/路徑（不能有 `-> -`）→ 印 PASS/FAIL。

抓的是：**真實 yt-dlp 的實際行為**。就是這層抓出了 4 個真 bug：

| bug | 只有 smoke 抓得到的原因 |
|---|---|
| `yt-dlp` 資產是 Python zipapp | stub 假設 binary 直接能跑 |
| `%(url)s` 回傳 `NA` | stub 假設回傳影片 URL |
| 需要 JS runtime | stub 不知道有這回事 |
| `%(playlist_index)s` 回傳 `NA` | stub 沒模擬這個欄位 |

## 完整驗證流程（改動後必跑）

```bash
# 1. 本地 stub 測試
for t in tests/test_*.sh; do bash "$t"; done
# 2. Docker build（bash 相容 + 真 install）
docker build -t ytdl-staging .
# 3. smoke：至少一個單一影片 + 一個播放清單
docker run --rm ytdl-staging bash tests/smoke.sh "<單一影片 URL>"
docker run --rm ytdl-staging bash tests/smoke.sh "<播放清單 URL>"
```

三者全綠才算驗證完成。
