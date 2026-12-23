#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
RQDL="$REPO_DIR/bin/rqdl"

TMP_BIN="$(mktemp -d)"
trap 'rm -rf "$TMP_BIN"' EXIT

cat > "$TMP_BIN/rqbit" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "ARGS:$*"
printf '%s\n' "RUST_LOG:${RUST_LOG:-}"
printf '\033[2m2026-12-01T21:45:08Z\033[0m \033[32m INFO\033[0m \033[2mrqbit\033[0m\033[2m:\033[0m [0] initializing 0.00%%\n'
printf '\033[2m2026-12-01T21:45:09Z\033[0m \033[32m INFO\033[0m \033[2mrqbit\033[0m\033[2m:\033[0m [0]: 50.00%% (50 MiB / 100 MiB), ↓10.00 MiB/s\n'
printf '\033[2m2026-12-01T21:45:10Z\033[0m \033[32m INFO\033[0m \033[2mrqbit\033[0m\033[2m:\033[0m [0]: 100.00%% (100 MiB / 100 MiB), ↓12.00 MiB/s\n'
printf '\033[2m2026-12-01T21:45:11Z\033[0m \033[33m WARN\033[0m \033[2mrqbit\033[0m\033[2m:\033[0m done warning\n'
exit "${MOCK_RQBIT_RC:-0}"
EOF
chmod +x "$TMP_BIN/rqbit"

# 1. Verify arguments, default RUST_LOG, single-line progress rewriting, and non-progress passthrough.
out="$(PATH="$TMP_BIN:$PATH" "$RQDL" -o /tmp/dir "magnet:?xt=urn:btih:abc")"

expected_prog=$'\r\033[K[0] initializing 0.00%\r\033[K[0]: 50.00% (50 MiB / 100 MiB), ↓10.00 MiB/s\r\033[K[0]: 100.00% (100 MiB / 100 MiB), ↓12.00 MiB/s'
case "$out" in
  *"ARGS:download -e -o /tmp/dir magnet:?xt=urn:btih:abc"*) ;;
  *) printf 'FAIL: unexpected args passed to rqbit:\n%s\n' "$out" >&2; exit 1 ;;
esac
case "$out" in
  *"RUST_LOG:rqbit=info,error"*) ;;
  *) printf 'FAIL: unexpected default RUST_LOG:\n%s\n' "$out" >&2; exit 1 ;;
esac
case "$out" in
  *"$expected_prog"$'\n'*"done warning"*) ;;
  *) printf 'FAIL: progress lines did not collapse onto a single rewritten line:\n%q\n' "$out" >&2; exit 1 ;;
esac

# 2. Verify trailing newline when output ends on a progress line.
cat > "$TMP_BIN/rqbit" <<'EOF'
#!/usr/bin/env bash
printf '\033[2m2026-12-01T21:45:10Z\033[0m \033[32m INFO\033[0m \033[2mrqbit\033[0m\033[2m:\033[0m [0]: 100.00%% (6 / 6)\n'
exit "${MOCK_RQBIT_RC:-0}"
EOF
chmod +x "$TMP_BIN/rqbit"

raw_end="$(PATH="$TMP_BIN:$PATH" "$RQDL" "magnet:?xt=urn:btih:abc"; printf 'X')"
expected_end=$'\r\033[K[0]: 100.00% (6 / 6)\nX'
if [ "$raw_end" != "$expected_end" ]; then
  printf 'FAIL: missing trailing newline after final progress line:\n%q\n' "$raw_end" >&2
  exit 1
fi

# 3. Verify exit code propagation.
rc=0
MOCK_RQBIT_RC=42 PATH="$TMP_BIN:$PATH" "$RQDL" "magnet:?xt=urn:btih:abc" >/dev/null || rc=$?
if [ "$rc" -ne 42 ]; then
  printf 'FAIL: expected exit code 42, got %s\n' "$rc" >&2
  exit 1
fi

# 4. Verify rqmag helper reads clipboard magnet link and forwards options intact.
cat > "$TMP_BIN/rqbit" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@"
EOF
chmod +x "$TMP_BIN/rqbit"
cat > "$TMP_BIN/wl-paste" <<'EOF'
#!/usr/bin/env bash
printf '%s\r\n' "${MOCK_CLIP:-}"
EOF
chmod +x "$TMP_BIN/wl-paste"

clip_url='magnet:?xt=urn:btih:abc&dn=Example&tr=udp%3A%2F%2Ftracker.example%3A1337'
out_mag="$(MOCK_CLIP="$clip_url" PATH="$TMP_BIN:$REPO_DIR/bin:$PATH" bash -c 'shopt -s expand_aliases; source "$1"; rqmag -o /tmp/dir' _ "$REPO_DIR/.bash_aliases")"
expected_mag=$'download\n-e\n-o\n/tmp/dir\n'"$clip_url"
if [ "$out_mag" != "$expected_mag" ]; then
  printf 'FAIL: rqmag forwarded unexpected args:\n%q\n' "$out_mag" >&2
  exit 1
fi

rc=0
MOCK_CLIP="not a magnet" PATH="$TMP_BIN:$REPO_DIR/bin:$PATH" bash -c 'shopt -s expand_aliases; source "$1"; rqmag -o .' _ "$REPO_DIR/.bash_aliases" >/dev/null 2>&1 || rc=$?
if [ "$rc" -ne 2 ]; then
  printf 'FAIL: expected rqmag exit code 2 for non-magnet clipboard, got %s\n' "$rc" >&2
  exit 1
fi

printf 'rqdl checks passed\n'
