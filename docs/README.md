# 專案文件（文檔地圖）

這份目錄是給「下一個接手這個專案、但對它完全不了解」的人看的。按順序讀：

| 順序 | 文件 | 內容 |
|---|---|---|
| 1 | [handover.md](handover.md) | **交接文檔**：現狀、關鍵決策、踩過的坑、已知限制、接下來可做的事。先讀這篇。 |
| 2 | [architecture.md](architecture.md) | 技術架構：元件、下載流程、report 格式、每個設計決策的理由。 |
| 3 | [development.md](development.md) | 開發流程：怎麼改程式、TDD、本地跑測試、Docker staging。 |
| 4 | [testing.md](testing.md) | 測試策略：三層測試、stub yt-dlp 原理、smoke test、每層各自抓什麼。 |
| 5 | [deployment.md](deployment.md) | 部署：交付物、上線前檢查清單、伺服器實測步驟、運維（觸發/告警/更新）。 |

另有一份原始實作計畫在 `docs/superpowers/plans/2026-12-02-youtube-downloader.md`（開發過程產物，非必讀）。

## 專案一句話

**YouTube 影片/播放清單下載器**：純 bash 腳本 + `yt-dlp`，打包成自包含 folder 丟到無 Claude 的 Xubuntu 26.04 伺服器上，`./install.sh` 裝環境、`./download.sh "<url>"` 下載。單一影片 → `downloads/`，播放清單 → `downloads/<清單名>/`，純文字 `report/report.log` 隨時查進度。

## 目錄結構

```
project_youtube_download/
├── README.md          # 使用者文件（也是出貨的一部分）
├── install.sh         # 出貨：裝 yt-dlp + node + 初始化目錄/report
├── download.sh        # 出貨：下載單一影片 / 遍歷播放清單
├── lib/report.sh      # 出貨：report 函式庫（被上面兩個 source）
├── tests/             # dev：測試（stub 測試 + smoke.sh）
├── Dockerfile         # dev：staging 測試用
├── .dockerignore      # dev
└── docs/              # dev：本目錄（不出貨）
    ├── README.md      # ← 本文件（文檔地圖）
    ├── handover.md
    ├── architecture.md
    ├── development.md
    ├── testing.md
    ├── deployment.md
    └── superpowers/plans/   # 原始實作計畫（過程產物）
```

> 執行時才產生的 `bin/`、`downloads/`、`report/` 不進版控，也不出貨。

## 目前狀態（2026-12-03）

- 功能完成、已驗證：**63 項 stub 測試** + **單一影片 / 播放清單兩個真實 smoke test** 全部通過。
- **git repo（branch `main`）**：本機已用 git 管版（`.gitignore` 排除產物目錄）。伺服器上仍只放 4 個出貨檔、無 git。
- 已透過 Docker staging（`ubuntu:26.04` 容器）抓到並修掉 4 個「stub 測不到」的真實環境 bug，詳見 handover.md。
