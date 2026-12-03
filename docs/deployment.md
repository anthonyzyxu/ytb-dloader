# 部署

## 1. 交付物（搬到伺服器的就是這 4 個）

```
install.sh        download.sh        lib/report.sh        README.md
```

**不搬**：`tests/`、`docs/`、`Dockerfile`、`.dockerignore`（都是開發/staging 用）。

## 2. 上線前必做檢查清單

- [ ] **在真實伺服器上實測一次**（Docker 驗證 ≠ 真實環境，這是最重要的一步，見 §3）。
- [ ] **保住可執行權限**：若用 zip 打包，`+x` 會丟，解壓後要 `chmod +x install.sh download.sh`；用 scp/rsync/tar 則會保留。
- [ ] **確認伺服器網路**：能連 GitHub（抓 yt-dlp）與 YouTube（下載）。
- [ ] **確認 locale 是 UTF-8**（`echo $LANG`，影響中文檔名/report）。至少 `zh_*.UTF-8` 或 `en_US.UTF-8`。
- [ ] **磁碟空間**：影片 100–200M/部，播放清單可能數 GB。工具目前**沒有**空間檢查。
- [ ] **第一次 install.sh 需 sudo**（裝 nodejs）。

## 3. 伺服器實測步驟

```bash
# 上傳後
sudo ./install.sh                      # 需 sudo（裝 node），或伺服器已有 node 則 ./install.sh
./bin/yt-dlp --version                 # 確認抓到 yt-dlp

./download.sh "<一個小影片>"            # 驗證單一下載 + report
./download.sh "<一個迷你播放清單>"       # 驗證遍歷 + 子資料夾 + 序號

cat report/report.log                  # 確認 OK 行是「真實標題 -> 真實路徑」，不是「-> -」
```

重點驗證：report 裡不能出現 `->  -`（那代表標題/路徑沒解析，或下載失敗）。

## 4. 觸發方式（依需求，二選一）

```bash
# 手動
./download.sh "<url>"

# cron 定時（例如每天 03:17 下載某清單）
17 3 * * * cd /path/to/project && ./download.sh "https://youtube.com/playlist?list=XXXX" >> /var/log/ytdl.log 2>&1
```

## 5. 失敗告警

`download.sh` 任何一筆失敗，退出碼就是 **1**。接告警的方式：

```bash
./download.sh "<url>" || echo "下載失敗" | mail -s "ytdl failed" you@example.com
```

## 6. 運維

- **yt-dlp 更新**：`yt-dlp_linux` 是自含式、`-U` 無效。YouTube 改版偶爾讓舊 yt-dlp 失效。更新方法：`rm -f bin/yt-dlp && sudo ./install.sh`。建議排每月一次。
- **report.log 增長**：每筆一行、很小，長期可接 `logrotate` 或定期清。
- **磁碟**：監控下載目錄所在磁碟的剩餘空間。
- **用非 root 跑** `download.sh`（只有 install.sh 的 node 安裝需要 root/sudo）。

## 7. 提醒

- 下載 YouTube 內容可能違反其服務條款，請確認下載的是自有或授權內容。
