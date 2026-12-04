#!/usr/bin/env bash
# install.sh — 安裝 yt-dlp 並初始化目錄與 report。
# 用法：./install.sh
# 可覆寫環境變數 YTDLP_URL 指定 yt-dlp binary 下載來源（預設官方 release 直鏈）。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="$SCRIPT_DIR/bin"
DL_DIR="$SCRIPT_DIR/downloads"
REPORT_DIR="$SCRIPT_DIR/report"

mkdir -p "$BIN_DIR" "$DL_DIR" "$REPORT_DIR"

# 用 yt-dlp_linux（自含式 binary，內建 Python），而非 yt-dlp（那是 Python zipapp，需系統 Python）
YTDLP_URL="${YTDLP_URL:-https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_linux}"

if [[ -x "$BIN_DIR/yt-dlp" ]] && "$BIN_DIR/yt-dlp" --version >/dev/null 2>&1; then
  echo "已安裝：$BIN_DIR/yt-dlp"
else
  installed=0
  if curl -fL --retry 3 -o "$BIN_DIR/yt-dlp" "$YTDLP_URL"; then
    chmod +x "$BIN_DIR/yt-dlp"
    if "$BIN_DIR/yt-dlp" --version >/dev/null 2>&1; then
      installed=1
    else
      rm -f "$BIN_DIR/yt-dlp"
    fi
  fi

  if [[ "$installed" -ne 1 ]] && command -v apt-get >/dev/null 2>&1; then
    echo "下載失敗，嘗試 apt-get 安裝…"
    if apt-get install -y yt-dlp; then
      installed=1
    fi
  fi

  if [[ "$installed" -ne 1 ]]; then
    echo "錯誤：無法安裝 yt-dlp（下載與 apt 皆失敗）。請檢查網路，或手動放置可執行的 yt-dlp 到 bin/yt-dlp。" >&2
    exit 1
  fi
  echo "安裝完成：$BIN_DIR/yt-dlp"
fi

# yt-dlp 2026 抓 YouTube 需要 JS runtime（node 或 deno）
if ! command -v node >/dev/null 2>&1 && ! command -v deno >/dev/null 2>&1; then
  echo "未偵測到 JS runtime（node/deno），yt-dlp 需要它。嘗試 apt-get 安裝 nodejs…"
  if command -v apt-get >/dev/null 2>&1; then
    apt-get update -qq && apt-get install -y nodejs
  fi
  # 再確認：apt 可能因權限不足或找不到套件而默默失敗
  if ! command -v node >/dev/null 2>&1 && ! command -v deno >/dev/null 2>&1; then
    echo "錯誤：無法安裝 JS runtime（node/deno）。請以 root 執行（sudo ./install.sh），或手動安裝後重跑。" >&2
    exit 1
  fi
fi

source "$SCRIPT_DIR/lib/report.sh"
report_init "$REPORT_DIR/report.log"

# 若透過 sudo 執行（SUDO_USER 有值），把產物歸還給原始使用者，
# 避免之後以非 root 身分跑 download.sh 時寫不進 bin/downloads/report
if [[ -n "${SUDO_USER:-}" ]]; then
  chown -R "$SUDO_USER:" "$BIN_DIR" "$DL_DIR" "$REPORT_DIR"
fi

echo "初始化完成：下載目錄 ${DL_DIR}、report ${REPORT_DIR}/report.log"
