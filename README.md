# YouTube 下載器

自包含的下載工具：把整個 folder 搬到伺服器（無需 Claude、無需 Python），跑一次安裝腳本，之後就能下載單一影片或遍歷播放清單。結果存子資料夾，純文字 report 隨時可查進度。

## 免責聲明

- 本工具僅供**個人備份、學習與研究**用途。下載受版權保護或受服務條款約束的內容，可能違反相關平台的使用條款或著作權法；使用前請確認您擁有下載該內容的合法權利。
- 本專案**不提供**任何線上託管、串流、再散佈或公開傳輸服務——它只是在您自己的機器上下載檔案的工具。
- **「YouTube」為 Google LLC 之商標**；本專案與 Google LLC / YouTube 無任何關聯、合作或背書關係。
- 使用者應對其使用行為自行負責；作者不對任何濫用、侵權或違反第三方條款的行為承擔責任。

## 需求

- Xubuntu 26.04（或其他含 `curl` 的 Linux）
- 對外網路（下載 yt-dlp 與影片）
- JS runtime：**node**（yt-dlp 2026 抓 YouTube 需要）。`install.sh` 若偵測不到 node/deno，會用 `apt-get` 自動安裝 nodejs（需 sudo/root）

## 安裝

```bash
./install.sh
```

會：抓官方 `yt-dlp_linux` 自含式 binary 到 `bin/`、安裝 JS runtime（nodejs，若缺）、建立 `downloads/` 與 `report/` 目錄、初始化 `report/report.log`。

## 使用

```bash
./download.sh "https://www.youtube.com/watch?v=xxxx"        # 單一影片
./download.sh "https://www.youtube.com/playlist?list=xxxx"  # 播放清單（逐個下載）
```

一個腳本自動判別：單一影片下到 `downloads/`；播放清單下到 `downloads/<清單名>/`（檔案名含播放序號，維持順序）。

## 下載位置

```
downloads/
├── 影片標題 [id].mp4                 # 單一影片
└── 播放清單名/
    ├── 001 - 影片標題 [id].mp4
    ├── 002 - 影片標題 [id].mp4
    └── ...
```

## report

```bash
cat report/report.log        # 看摘要與歷史
tail -f report/report.log    # 播放清單下載中即時追蹤
```

第 1 行是摘要（已下載 X / 總 Y，失敗 Z，跳過 W，每 10 筆與結束時刷新）；之後每下載一筆 append 一行（時間、狀態、標題、路徑）。任何一筆失敗會記 `FAIL` 並把失敗原因印到終端，但迴圈會繼續下下一項；最後有失敗則腳本退出碼為 1（可用來接伺服器告警）。

## 限制

- **只下載，不轉檔**：格式固定單檔含音軌的最佳畫質（`-f b`），畫質上限受平台單檔格式限制（多數影片僅 360p）。要更高畫質需另啟 ffmpeg 合併，本工具不處理。
- watch URL 若帶 `&list=` 參數會被當作播放清單處理。
- 重跑同一 URL 會自動跳過已下載的檔案（記 `SKIP`），不會重複下載。

## 開發者文件

交接、架構、開發流程、測試、部署等文件在 `docs/` 目錄，請從 [docs/README.md](docs/README.md) 開始。
