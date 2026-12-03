#!/usr/bin/env bash
# 測試 lib/report.sh
set -euo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$TEST_DIR/.." && pwd)"

source "$ROOT_DIR/tests/lib.sh"
source "$ROOT_DIR/lib/report.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# report_init 建立檔案，第 1 行是摘要
report_init "$TMP/r.log"
assert_file_exists "$TMP/r.log" "report_init 建立檔案"
first="$(head -n1 "$TMP/r.log")"
assert_contains "$first" "狀態:" "初始摘要含 狀態:"
assert_contains "$first" "最後更新" "初始摘要含 最後更新"

# report_init 對不存在的路徑會建立父目錄
report_init "$TMP/deep/nested/r2.log"
assert_file_exists "$TMP/deep/nested/r2.log" "report_init 建立父目錄"

# report_append 增加一行歷史
before="$(wc -l < "$TMP/r.log" | tr -d '[:space:]')"
report_append "$TMP/r.log" OK "標題 A" "/tmp/a.mp4"
after="$(wc -l < "$TMP/r.log" | tr -d '[:space:]')"
assert_eq "$after" "$((before + 1))" "report_append 增加一行"
line="$(tail -n1 "$TMP/r.log")"
assert_contains "$line" "$(date '+%Y-%m-%d')" "歷史行含時間戳（日期）"
assert_contains "$line" "OK" "歷史行含狀態 OK"
assert_contains "$line" "標題 A" "歷史行含標題"
assert_contains "$line" "->" "歷史行含 ->"
assert_contains "$line" "/tmp/a.mp4" "歷史行含路徑"

# 三筆歷史後 set_summary 保留歷史
report_append "$TMP/r.log" FAIL "標題 B" "-"
report_append "$TMP/r.log" SKIP "標題 C" "-"
report_set_summary "$TMP/r.log" "狀態: 已下載 2 / 總 3，失敗 0，跳過 1"
first2="$(head -n1 "$TMP/r.log")"
assert_contains "$first2" "已下載 2" "摘要更新含 已下載 2"
assert_contains "$first2" "最後更新" "摘要更新含 最後更新"
total="$(wc -l < "$TMP/r.log" | tr -d '[:space:]')"
assert_eq "$total" "4" "set_summary 後仍是 4 行（1 摘要 + 3 歷史）"

# 標題含換行/tab 仍保持一筆一行
before_nl="$(wc -l < "$TMP/r.log" | tr -d '[:space:]')"
report_append "$TMP/r.log" OK $'含\n換行\t標題' "/tmp/x.mp4"
after_nl="$(wc -l < "$TMP/r.log" | tr -d '[:space:]')"
assert_eq "$after_nl" "$((before_nl + 1))" "含換行/tab 標題仍只增一行"
assert_contains "$(tail -n1 "$TMP/r.log")" "含 換行 標題" "換行/tab 被替換成空白"

# report_set_summary 對不存在檔不崩潰
report_set_summary "$TMP/never.log" "狀態: 已下載 1 / 總 1，失敗 0，跳過 0"
assert_file_exists "$TMP/never.log" "set_summary 可對不存在檔建立"
never_lines="$(wc -l < "$TMP/never.log" | tr -d '[:space:]')"
assert_eq "$never_lines" "1" "不存在檔 set_summary 後 1 行"

finish
