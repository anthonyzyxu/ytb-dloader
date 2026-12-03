#!/usr/bin/env bash
# 整合測試：install.sh → download.sh 端到端（stub yt-dlp，不靠網路）
set -euo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$TEST_DIR/.." && pwd)"

source "$ROOT_DIR/tests/lib.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

FAKE="$TMP/fake-ytdlp"
P="$TMP/project"
mkdir -p "$P/lib"

# stub yt-dlp：同時當 install.sh 的 YTDLP_URL 來源，與 download.sh 的 bin/yt-dlp
cat > "$FAKE" <<'STUB_EOF'
#!/usr/bin/env bash
OUT_TMPL=""; PRINT_TMPL=""; URL=""; prev=""
for a in "$@"; do
  if [[ "$prev" == "-o" ]]; then OUT_TMPL="$a"; prev=""; continue; fi
  if [[ "$prev" == "--print" ]]; then PRINT_TMPL="$a"; prev=""; continue; fi
  case "$a" in
    -o|--print) prev="$a" ;;
    -*) ;;
    *) URL="$a" ;;
  esac
done
case "$URL" in *playlist*) is_playlist=1 ;; *) is_playlist=0 ;; esac
if [[ "$PRINT_TMPL" == "%(webpage_url)s" ]]; then
  if [[ "$URL" == *empty* ]]; then exit 0; elif (( is_playlist )); then printf 'https://x/v1\nhttps://x/v2\nhttps://x/v3\n'; else printf '%s\n' "$URL"; fi
  exit 0
fi
if [[ "$PRINT_TMPL" == "%(playlist_title)s" ]]; then
  if [[ "$URL" == *unsafe* ]]; then printf 'A/B:C\n'; else printf '我的清單\n'; fi
  exit 0
fi
dir="${OUT_TMPL%/*}"; base="${URL##*/}"; title="標題-$base"
if [[ "$URL" == *fail* ]]; then echo "ERROR" >&2; exit 1; fi
file="$dir/$title.mp4"
if [[ -e "$file" ]]; then exit 0; fi
sep=""; between="${PRINT_TMPL#*%(title)s}"; sep="${between%%%(filepath)s*}"
mkdir -p "$dir"; : > "$file"; printf '%s%s%s\n' "$title" "$sep" "$file"; exit 0
STUB_EOF
chmod +x "$FAKE"

# 複製整個專案
cp "$ROOT_DIR/install.sh" "$P/install.sh"
cp "$ROOT_DIR/download.sh" "$P/download.sh"
cp "$ROOT_DIR/lib/report.sh" "$P/lib/report.sh"

# 1. install.sh
( cd "$P" && YTDLP_URL="file://$FAKE" bash install.sh >/dev/null 2>&1 )
assert_file_exists "$P/bin/yt-dlp" "整合：install 產出 bin/yt-dlp"
assert_dir_exists "$P/downloads" "整合：downloads/ 存在"
assert_dir_exists "$P/report" "整合：report/ 存在"

# 2. download.sh 單一影片
( cd "$P" && bash download.sh "https://x/video1" >/dev/null 2>&1 )
n="$(find "$P/downloads" -maxdepth 1 -type f | wc -l | tr -d '[:space:]')"
assert_eq "$n" "1" "整合：單一影片 1 檔"

# 3. download.sh 播放清單
( cd "$P" && bash download.sh "https://x/playlist" >/dev/null 2>&1 )
n="$(find "$P/downloads/我的清單" -maxdepth 1 -type f | wc -l | tr -d '[:space:]')"
assert_eq "$n" "3" "整合：播放清單 3 檔"

# 4. report 摘要反映最後一次執行（播放清單 3/3）
assert_contains "$(head -n1 "$P/report/report.log")" "已下載 3 / 總 3" "整合：摘要 3/3"
oks="$(grep -c " OK " "$P/report/report.log" || true)"
assert_eq "$oks" "4" "整合：歷史累計 4 筆 OK"

# 5. README 存在（綁定 Task 4 產物）
assert_file_exists "$ROOT_DIR/README.md" "整合：README.md 存在"

finish
