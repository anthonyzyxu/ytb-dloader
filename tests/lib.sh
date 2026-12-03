# assert 小工具，供各測試腳本 source。
# 設計：不做 set -e，累計通過/失敗，由 finish() 決定退出碼。

PASS_COUNT=0
FAIL_COUNT=0

assert_eq() {
  local actual="$1" expected="$2" msg="$3"
  if [[ "$actual" == "$expected" ]]; then
    PASS_COUNT=$((PASS_COUNT + 1))
    echo "ok: $msg"
  else
    FAIL_COUNT=$((FAIL_COUNT + 1))
    echo "FAIL: $msg (expected [$expected], got [$actual])"
  fi
}

assert_contains() {
  local haystack="$1" needle="$2" msg="$3"
  if [[ "$haystack" == *"$needle"* ]]; then
    PASS_COUNT=$((PASS_COUNT + 1))
    echo "ok: $msg"
  else
    FAIL_COUNT=$((FAIL_COUNT + 1))
    echo "FAIL: $msg (missing [$needle] in [$haystack])"
  fi
}

assert_file_exists() {
  local path="$1" msg="$2"
  if [[ -f "$path" ]]; then
    PASS_COUNT=$((PASS_COUNT + 1))
    echo "ok: $msg"
  else
    FAIL_COUNT=$((FAIL_COUNT + 1))
    echo "FAIL: $msg (file not found: $path)"
  fi
}

assert_dir_exists() {
  local path="$1" msg="$2"
  if [[ -d "$path" ]]; then
    PASS_COUNT=$((PASS_COUNT + 1))
    echo "ok: $msg"
  else
    FAIL_COUNT=$((FAIL_COUNT + 1))
    echo "FAIL: $msg (dir not found: $path)"
  fi
}

assert_executable() {
  local path="$1" msg="$2"
  if [[ -x "$path" ]]; then
    PASS_COUNT=$((PASS_COUNT + 1))
    echo "ok: $msg"
  else
    FAIL_COUNT=$((FAIL_COUNT + 1))
    echo "FAIL: $msg (not executable: $path)"
  fi
}

finish() {
  echo "=== $PASS_COUNT passed, $FAIL_COUNT failed ==="
  if (( FAIL_COUNT > 0 )); then
    exit 1
  fi
}
