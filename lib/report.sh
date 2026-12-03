#!/usr/bin/env bash
# report 函式庫：純文字 report 的 init / append / set_summary。
# 檔案格式：
#   第 1 行  = 即時摘要：狀態: 已下載 {d} / 總 {t}，失敗 {f}，跳過 {s} | 最後更新 {ts}
#   第 2 行起 = 歷史：    [{ts}] {OK|FAIL|SKIP}  {title}  ->  {path}
set -euo pipefail

_report_ts() {
  date '+%Y-%m-%d %H:%M:%S'
}

report_init() {
  local logfile="$1"
  mkdir -p "$(dirname "$logfile")"
  if [[ ! -s "$logfile" ]]; then
    printf '狀態: 已下載 0 / 總 0，失敗 0，跳過 0 | 最後更新 %s\n' "$(_report_ts)" > "$logfile"
  fi
}

report_append() {
  local logfile="$1" status="$2" title="$3" path="$4"
  # 標題/路徑若含換行/tab，會讓一筆記錄分裂成多行；先換成空白，維持一筆一行
  title="${title//$'\n'/ }"; title="${title//$'\t'/ }"; title="${title//$'\r'/ }"
  path="${path//$'\n'/ }"; path="${path//$'\t'/ }"; path="${path//$'\r'/ }"
  printf '[%s] %s  %s  ->  %s\n' "$(_report_ts)" "$status" "$title" "$path" >> "$logfile"
}

report_set_summary() {
  local logfile="$1" summary="$2"
  local tmp="${logfile}.tmp.$$"
  {
    printf '%s | 最後更新 %s\n' "$summary" "$(_report_ts)"
    if [[ -f "$logfile" ]]; then
      tail -n +2 "$logfile"
    fi
  } > "$tmp"
  mv "$tmp" "$logfile"
}
