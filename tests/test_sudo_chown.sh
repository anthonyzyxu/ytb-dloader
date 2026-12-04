#!/usr/bin/env bash
# 測試 install.sh 透過 sudo 執行（SUDO_USER 有值）時，會把產物 chown 回給原始使用者。
# 需要 root 才能驗證 chown 效果；非 root（本機 Mac）則 skip。此測試在 Docker build 內（root）跑。
set -euo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$TEST_DIR/.." && pwd)"
source "$ROOT_DIR/tests/lib.sh"

if [[ "$(id -u)" -ne 0 ]]; then
  echo "SKIP：test_sudo_chown 需要 root（在 Docker 容器內跑）"
  exit 0
fi
if ! command -v useradd >/dev/null 2>&1; then
  echo "SKIP：無 useradd"
  exit 0
fi

TUSER="ytdltest$$"
useradd -m "$TUSER" 2>/dev/null || { echo "SKIP：無法建立測試使用者"; exit 0; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"; userdel -r "$TUSER" 2>/dev/null || true' EXIT

cat > "$TMP/fake-ytdlp" <<'EOF'
#!/usr/bin/env bash
printf 'fake 1.0\n'
EOF
chmod +x "$TMP/fake-ytdlp"

cp "$ROOT_DIR/install.sh" "$TMP/install.sh"
mkdir -p "$TMP/lib"
cp "$ROOT_DIR/lib/report.sh" "$TMP/lib/report.sh"

# 模擬 sudo：以 root 跑，設 SUDO_USER=測試使用者
( cd "$TMP" && SUDO_USER="$TUSER" YTDLP_URL="file://$TMP/fake-ytdlp" bash install.sh >/dev/null 2>&1 )

assert_eq "$(stat -c %U "$TMP/bin")" "$TUSER" "bin/ 歸還給 SUDO_USER"
assert_eq "$(stat -c %U "$TMP/downloads")" "$TUSER" "downloads/ 歸還給 SUDO_USER"
assert_eq "$(stat -c %U "$TMP/report")" "$TUSER" "report/ 歸還給 SUDO_USER"

finish
