#!/usr/bin/env bash
# smoke.sh — 用真實 yt-dlp 下載一個真實影片/播放清單，做端到端驗證。
# 用法：bash tests/smoke.sh "<youtube 影片或播放清單 URL>"
# 注意：會清空本專案的 downloads/ 與 report/（在容器內跑，無害）。
set -euo pipefail

URL="${1:?用法：bash tests/smoke.sh \"<URL>\"}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$ROOT_DIR"

rm -rf downloads report

./install.sh
./download.sh "$URL"

echo "=== 下載檔案 ==="
find downloads -type f | sort

echo "=== report ==="
cat report/report.log

# 驗證：必須有 OK 記錄，且不能出現「-> -」（代表標題/路徑沒解析到，或下載失敗）
if ! grep -q -- "] OK " report/report.log; then
  echo "FAIL：沒有 OK 記錄" >&2
  exit 1
fi
if grep -q -- "->  -" report/report.log; then
  echo "FAIL：report 出現「-> -」（標題/路徑未解析，或下載失敗）" >&2
  exit 1
fi

echo "PASS：smoke test 通過"
