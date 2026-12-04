#!/usr/bin/env bash
# 測試 install.sh
set -euo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$TEST_DIR/.." && pwd)"

source "$ROOT_DIR/tests/lib.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# 準備：複製 install.sh 與 lib/report.sh、建立假 yt-dlp
cp "$ROOT_DIR/install.sh" "$TMP/install.sh"
mkdir -p "$TMP/lib"
cp "$ROOT_DIR/lib/report.sh" "$TMP/lib/report.sh"
cat > "$TMP/fake-ytdlp" <<'EOF'
#!/usr/bin/env bash
printf 'fake 1.0\n'
EOF
chmod +x "$TMP/fake-ytdlp"

# 成功安裝
( cd "$TMP" && YTDLP_URL="file://$TMP/fake-ytdlp" bash install.sh )
assert_file_exists "$TMP/bin/yt-dlp" "install 產出 bin/yt-dlp"
assert_executable "$TMP/bin/yt-dlp" "bin/yt-dlp 可執行"
assert_dir_exists "$TMP/downloads" "install 建立 downloads/"
assert_dir_exists "$TMP/report" "install 建立 report/"
assert_file_exists "$TMP/report/report.log" "install 初始化 report.log"
first="$(head -n1 "$TMP/report/report.log")"
assert_contains "$first" "狀態:" "report.log 第 1 行含 狀態:"

# 冪等：再跑一次不報錯、不重寫壞 report
( cd "$TMP" && YTDLP_URL="file://$TMP/fake-ytdlp" bash install.sh )
assert_file_exists "$TMP/bin/yt-dlp" "重跑後 bin/yt-dlp 仍在"
lines="$(wc -l < "$TMP/report/report.log" | tr -d '[:space:]')"
assert_eq "$lines" "1" "重跑後 report.log 仍 1 行（不重寫）"

# 失敗路徑：curl 抓不到、無 apt 備援 → 退出 1 + 錯誤訊息
rm -rf "$TMP/bin"
set +e
out="$( cd "$TMP" && YTDLP_URL="file://$TMP/nonexistent" bash install.sh 2>&1 )"
rc=$?
set -e
assert_eq "$rc" "1" "安裝失敗退出碼 1"
assert_contains "$out" "錯誤" "失敗時印錯誤訊息"

# 無 node（且無 apt）→ 退出 1 + 提示 JS runtime
# 僅在「無 apt」的環境（例如 macOS）跑；Linux 容器有 apt、此分支不可達
if ! command -v apt-get >/dev/null 2>&1; then
  rm -rf "$TMP/bin"
  set +e
  out="$( cd "$TMP" && YTDLP_URL="file://$TMP/fake-ytdlp" PATH="/usr/bin:/bin" bash install.sh 2>&1 )"
  rc=$?
  set -e
  assert_eq "$rc" "1" "無 node 且無 apt：退出碼 1"
  assert_contains "$out" "JS runtime" "無 node：提示 JS runtime 錯誤"
fi

finish
