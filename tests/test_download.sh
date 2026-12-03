#!/usr/bin/env bash
# 測試 download.sh（用 stub yt-dlp，不靠真實網路）
set -euo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$TEST_DIR/.." && pwd)"

source "$ROOT_DIR/tests/lib.sh"

# 一次寫好 stub yt-dlp，各測試專案再複製進去
STUB="$(mktemp)"
trap 'rm -rf "$STUB"' EXIT
cat > "$STUB" <<'STUB_EOF'
#!/usr/bin/env bash
# stub yt-dlp：模擬 download.sh 的兩種呼叫形狀
OUT_TMPL=""
PRINT_TMPL=""
URL=""
prev=""
for a in "$@"; do
  if [[ "$prev" == "-o" ]]; then OUT_TMPL="$a"; prev=""; continue; fi
  if [[ "$prev" == "--print" ]]; then PRINT_TMPL="$a"; prev=""; continue; fi
  case "$a" in
    -o|--print) prev="$a" ;;
    -*) ;;
    *) URL="$a" ;;
  esac
done

case "$URL" in
  *playlist*) is_playlist=1 ;;
  *) is_playlist=0 ;;
esac

if [[ "$PRINT_TMPL" == "%(webpage_url)s" ]]; then
  if [[ "$URL" == *empty* ]]; then
    exit 0
  elif (( is_playlist )); then
    if [[ "$URL" == *fail* ]]; then
      printf 'https://x/v1\nhttps://x/failv2\nhttps://x/v3\n'
    else
      printf 'https://x/v1\nhttps://x/v2\nhttps://x/v3\n'
    fi
  else
    printf '%s\n' "$URL"
  fi
  exit 0
fi

if [[ "$PRINT_TMPL" == "%(playlist_title)s" ]]; then
  if [[ "$URL" == *unsafe* ]]; then printf 'A/B:C\n';
  elif [[ "$URL" == *dotdot* ]]; then printf '..\n';
  else printf '我的清單\n'; fi
  exit 0
fi

# 下載呼叫（有 -o）
dir="${OUT_TMPL%/*}"
base="${URL##*/}"
title="標題-$base"

if [[ "$URL" == *fail* ]]; then
  echo "ERROR: simulated failure for $URL" >&2
  exit 1
fi

file="$dir/$title.mp4"
if [[ -e "$file" ]]; then
  # 模擬 -q 吞掉 "has already been downloaded"：不印任何訊息，純 exit 0
  exit 0
fi

# 分隔子＝樣板裡 %(title)s 與 %(filepath)s 之間的文字（真實 yt-dlp 不解碼 \t）
sep=""
between="${PRINT_TMPL#*%(title)s}"
sep="${between%%%(filepath)s*}"

mkdir -p "$dir"
: > "$file"
printf '%s%s%s\n' "$title" "$sep" "$file"
exit 0
STUB_EOF
chmod +x "$STUB"

make_project() {
  local d
  d="$(mktemp -d)"
  cp "$ROOT_DIR/download.sh" "$d/download.sh"
  mkdir -p "$d/lib" "$d/bin"
  cp "$ROOT_DIR/lib/report.sh" "$d/lib/report.sh"
  cp "$STUB" "$d/bin/yt-dlp"
  echo "$d"
}

# --- 1. 單一影片 ---
P=$(make_project)
( cd "$P" && bash download.sh "https://x/video1" )
n="$(find "$P/downloads" -maxdepth 1 -type f | wc -l | tr -d '[:space:]')"
assert_eq "$n" "1" "單一影片：downloads/ 有 1 檔"
oks="$(grep -c " OK " "$P/report/report.log" || true)"
assert_eq "$oks" "1" "單一影片：report 有 1 筆 OK"
assert_contains "$(head -n1 "$P/report/report.log")" "已下載 1 / 總 1" "單一影片：摘要 1/1"
line2="$(sed -n '2p' "$P/report/report.log")"
assert_contains "$line2" "標題-video1" "單一影片：report 含真實標題"
assert_contains "$line2" "標題-video1.mp4" "單一影片：report 含真實路徑"

# --- 2. 播放清單全部成功 ---
P=$(make_project)
( cd "$P" && bash download.sh "https://x/playlist" )
n="$(find "$P/downloads/我的清單" -maxdepth 1 -type f | wc -l | tr -d '[:space:]')"
assert_eq "$n" "3" "播放清單：子資料夾 3 檔"
oks="$(grep -c " OK " "$P/report/report.log" || true)"
assert_eq "$oks" "3" "播放清單：report 3 筆 OK"
assert_contains "$(head -n1 "$P/report/report.log")" "已下載 3 / 總 3" "播放清單：摘要 3/3"

# --- 3. 播放清單中途 v2 失敗 ---
P=$(make_project)
set +e
out="$( cd "$P" && bash download.sh "https://x/playlist-fail" 2>&1 )"
rc=$?
set -e
assert_eq "$rc" "1" "中途失敗：退出碼 1"
assert_contains "$out" "下載失敗" "中途失敗：終端印出失敗提示"
assert_contains "$out" "ERROR" "中途失敗：終端印出 yt-dlp 錯誤"
fails="$(grep -c " FAIL " "$P/report/report.log" || true)"
assert_eq "$fails" "1" "中途失敗：1 筆 FAIL"
oks="$(grep -c " OK " "$P/report/report.log" || true)"
assert_eq "$oks" "2" "中途失敗：2 筆 OK"
assert_contains "$(head -n1 "$P/report/report.log")" "已下載 2 / 總 3" "中途失敗：摘要 2/3"

# --- 4. 單一影片重跑 → SKIP ---
P=$(make_project)
( cd "$P" && bash download.sh "https://x/video1" )
( cd "$P" && bash download.sh "https://x/video1" )
skips="$(grep -c " SKIP " "$P/report/report.log" || true)"
assert_eq "$skips" "1" "重跑：1 筆 SKIP"
oks="$(grep -c " OK " "$P/report/report.log" || true)"
assert_eq "$oks" "1" "重跑：仍 1 筆 OK"
assert_contains "$(head -n1 "$P/report/report.log")" "跳過 1" "重跑：摘要含 跳過 1"

# --- 5. 缺參數 ---
P=$(make_project)
set +e
out="$( cd "$P" && bash download.sh 2>&1 )"
rc=$?
set -e
assert_eq "$rc" "2" "缺參數：退出碼 2"
assert_contains "$out" "用法" "缺參數：印 usage"

# --- 6. 不安全的清單標題被 sanitize ---
P=$(make_project)
( cd "$P" && bash download.sh "https://x/playlist-unsafe" )
assert_dir_exists "$P/downloads/A_B_C" "不安全的標題 sanitize 成 A_B_C"
n="$(find "$P/downloads/A_B_C" -maxdepth 1 -type f | wc -l | tr -d '[:space:]')"
assert_eq "$n" "3" "sanitize 後子資料夾 3 檔"

# --- 7. 無可下載項目 ---
P=$(make_project)
set +e
out="$( cd "$P" && bash download.sh "https://x/empty" 2>&1 )"
rc=$?
set -e
assert_eq "$rc" "1" "無項目：退出碼 1"
assert_contains "$out" "無法取得" "無項目：印錯誤訊息"

# --- 8. URL 含空白 ---
P=$(make_project)
( cd "$P" && bash download.sh "https://x/video with space" )
n="$(find "$P/downloads" -maxdepth 1 -type f | wc -l | tr -d '[:space:]')"
assert_eq "$n" "1" "含空白 URL：1 檔"

# --- 9. 清單標題為 .. 回退 playlist ---
P=$(make_project)
( cd "$P" && bash download.sh "https://x/playlist-dotdot" )
assert_dir_exists "$P/downloads/playlist" "標題 .. 回退成 playlist"
n="$(find "$P/downloads/playlist" -maxdepth 1 -type f | wc -l | tr -d '[:space:]')"
assert_eq "$n" "3" ".. 回退後子資料夾 3 檔"

# --- 10. 未裝 yt-dlp → 清楚錯誤 ---
P=$(make_project)
rm -f "$P/bin/yt-dlp"
set +e
out="$( cd "$P" && bash download.sh "https://x/video1" 2>&1 )"
rc=$?
set -e
assert_eq "$rc" "1" "未裝 yt-dlp：退出碼 1"
assert_contains "$out" "install.sh" "未裝 yt-dlp：提示先執行 install.sh"

finish
