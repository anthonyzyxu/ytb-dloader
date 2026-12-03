#!/usr/bin/env bash
# download.sh — 下載 YouTube 單一影片或遍歷播放清單。
# 用法：./download.sh "<youtube 影片或播放清單 URL>"
# 單一影片 → downloads/；播放清單 → downloads/<清單名>/
# report：report/report.log（第 1 行摘要，之後逐筆歷史）
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DL_DIR="$SCRIPT_DIR/downloads"
REPORT_DIR="$SCRIPT_DIR/report"
LOG="$REPORT_DIR/report.log"

source "$SCRIPT_DIR/lib/report.sh"

usage() {
  echo "用法：$0 \"<youtube 影片或播放清單 URL>\""
  echo "  單一影片 → downloads/；播放清單 → downloads/<清單名>/"
  echo "  進度與結果：report/report.log"
}

ytdlp() {
  if [[ -x "$SCRIPT_DIR/bin/yt-dlp" ]]; then
    "$SCRIPT_DIR/bin/yt-dlp" "$@"
  else
    yt-dlp "$@"
  fi
}

sanitize() {
  printf '%s' "$1" | tr '/:*?"<>|' '_' | tr -d '[:cntrl:]'
}

[[ $# -ge 1 ]] || { usage; exit 2; }
URL="$1"

if ! { [[ -x "$SCRIPT_DIR/bin/yt-dlp" ]] || command -v yt-dlp >/dev/null 2>&1; }; then
  echo "錯誤：找不到 yt-dlp，請先執行 ./install.sh。" >&2
  exit 1
fi

mkdir -p "$DL_DIR" "$REPORT_DIR"
report_init "$LOG"

# 攤平：單一影片＝1 行、播放清單＝N 行
URLS=()
while IFS= read -r line; do
  [[ -n "$line" ]] && URLS+=("$line")
done < <(ytdlp --flat-playlist --js-runtimes node --print "%(webpage_url)s" "$URL")

TOTAL="${#URLS[@]}"
if (( TOTAL == 0 )); then
  echo "錯誤：無法取得可下載項目（URL 無效或無內容）。" >&2
  exit 1
fi

if (( TOTAL == 1 )); then
  OUTDIR="$DL_DIR"
else
  if TITLE="$(ytdlp --flat-playlist --js-runtimes node --print "%(playlist_title)s" "$URL")"; then
    TITLE="${TITLE%%$'\n'*}"
  else
    TITLE=""
  fi
  SUB="$(sanitize "$TITLE")"
  case "$SUB" in ""|"."|"..") SUB="playlist" ;; esac
  SUB="${SUB:0:80}"
  OUTDIR="$DL_DIR/$SUB"
  mkdir -p "$OUTDIR"
fi

ok_cnt=0
fail_cnt=0
skip_cnt=0
idx=0
for u in "${URLS[@]}"; do
  idx=$((idx + 1))
  if (( TOTAL == 1 )); then
    item_tmpl="$OUTDIR/%(title)s [%(id)s].%(ext)s"
  else
    # 序號用 bash 迴圈計數（逐個下載時 yt-dlp 的 %(playlist_index)s 會是 NA）
    item_tmpl="$OUTDIR/$(printf '%03d' "$idx") - %(title)s [%(id)s].%(ext)s"
  fi
  if out="$(ytdlp -q --no-warnings -f b --no-overwrites --continue --no-mtime \
        --js-runtimes node \
        --print $'after_move:%(title)s\t%(filepath)s' -o "$item_tmpl" "$u" 2>&1)"; then
    rc=0
  else
    rc=$?
  fi

  if (( rc == 0 )); then
    if [[ "$out" == *$'\t'* ]]; then
      IFS=$'\t' read -r title path <<< "$out"
      status=OK; ok_cnt=$((ok_cnt + 1))
    else
      status=SKIP; title="$u"; path="-"; skip_cnt=$((skip_cnt + 1))
    fi
  else
    status=FAIL; title="$u"; path="-"; fail_cnt=$((fail_cnt + 1))
    echo "下載失敗：$u" >&2
    if [[ -n "$out" ]]; then
      printf '%s\n' "$out" >&2
    fi
  fi

  report_append "$LOG" "$status" "$title" "$path"
  processed=$((ok_cnt + fail_cnt + skip_cnt))
  # 摘要每 10 筆（或最後一筆）才重寫，避免大型播放清單 O(N²) 重寫整檔
  if (( processed % 10 == 0 )) || (( processed == TOTAL )); then
    report_set_summary "$LOG" "狀態: 已下載 ${ok_cnt} / 總 ${TOTAL}，失敗 ${fail_cnt}，跳過 ${skip_cnt}"
  fi
done

exit $(( fail_cnt > 0 ))
