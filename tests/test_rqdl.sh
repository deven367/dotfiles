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

# Restore rich mock rqbit for clipboard, stdin, help, and width-truncation checks.
cat > "$TMP_BIN/rqbit" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "ARGS:$*"
printf '\033[2m2026-12-01T21:45:09Z\033[0m \033[32m INFO\033[0m \033[2mrqbit\033[0m\033[2m:\033[0m [0]: 99.96%% (36.31Gi / 36.33Gi), ↓14.75 MiB/s, ↑0.00 MiB/s (60.53Mi), ETA: 1.084s\n'
exit "${MOCK_RQBIT_RC:-0}"
EOF
chmod +x "$TMP_BIN/rqbit"

# 4. Verify clipboard fallback when no target is provided (with and without options).
cat > "$TMP_BIN/wl-paste" <<'EOF'
#!/usr/bin/env bash
printf '  %s\n' "${MOCK_CLIP:-}"
EOF
chmod +x "$TMP_BIN/wl-paste"

clip_url='magnet:?xt=urn:btih:abc&dn=Example&tr=udp%3A%2F%2Ftracker.example%3A1337'
out_clip="$(MOCK_CLIP="$clip_url" PATH="$TMP_BIN:$PATH" "$RQDL" -o /tmp/dir </dev/null 2>"$TMP_BIN/clip.err")"
case "$out_clip" in
  *"ARGS:download -e -o /tmp/dir $clip_url"*) ;;
  *) printf 'FAIL: clipboard URL was not forwarded with -o:\n%s\n' "$out_clip" >&2; exit 1 ;;
esac
case "$(cat "$TMP_BIN/clip.err")" in
  *"rqdl: using clipboard URL: magnet:?xt=urn:btih:abc"*) ;;
  *) printf 'FAIL: missing clipboard notice on stderr:\n%s\n' "$(cat "$TMP_BIN/clip.err")" >&2; exit 1 ;;
esac

# 5. Verify non-URL clipboard content is rejected cleanly (exit 2) when non-interactive.
rc=0
MOCK_CLIP="not a magnet link" PATH="$TMP_BIN:$PATH" "$RQDL" -o . </dev/null >/dev/null 2>"$TMP_BIN/nonurl.err" || rc=$?
if [ "$rc" -ne 2 ]; then
  printf 'FAIL: expected exit code 2 for non-URL clipboard, got %s\n' "$rc" >&2
  exit 1
fi

# 6. Verify piped stdin URL works (and preserves & parameters).
out_stdin="$(printf '%s\n' "$clip_url" | MOCK_CLIP="https://should-not-win.example/a.torrent" PATH="$TMP_BIN:$PATH" "$RQDL" -o .)"
case "$out_stdin" in
  *"ARGS:download -e -o . $clip_url"*) ;;
  *) printf 'FAIL: piped stdin URL was not forwarded:\n%s\n' "$out_stdin" >&2; exit 1 ;;
esac

# 7. Verify --help passes directly to rqbit without reading clipboard or adding -e.
out_help="$(MOCK_CLIP="$clip_url" PATH="$TMP_BIN:$PATH" "$RQDL" --help </dev/null)"
case "$out_help" in
  *"ARGS:download --help"*) ;;
  *) printf 'FAIL: --help did not pass straight through:\n%s\n' "$out_help" >&2; exit 1 ;;
esac

# 7b. Verify a dangling option expecting a value (-o) does not consume the clipboard URL.
out_dangling="$(MOCK_CLIP="$clip_url" PATH="$TMP_BIN:$PATH" "$RQDL" -o </dev/null)"
case "$out_dangling" in
  *"ARGS:download -e -o"*) ;;
  *) printf 'FAIL: dangling -o did not pass through as-is:\n%s\n' "$out_dangling" >&2; exit 1 ;;
esac
case "$out_dangling" in
  *"$clip_url"*) printf 'FAIL: dangling -o unexpectedly consumed clipboard URL:\n%s\n' "$out_dangling" >&2; exit 1 ;;
  *) ;;
esac

# 8. Verify narrow-terminal width truncation prevents wrapping past RQDL_COLS-1.
out_narrow="$(RQDL_COLS=30 PATH="$TMP_BIN:$PATH" "$RQDL" "magnet:?xt=urn:btih:abc")"
expected_narrow=$'\r\033[K[0]: 99.96% (36.31Gi / 36.33…'
case "$out_narrow" in
  *"$expected_narrow"*) ;;
  *) printf 'FAIL: progress line was not truncated to RQDL_COLS-1:\n%q\n' "$out_narrow" >&2; exit 1 ;;
esac

# 9. Verify SIGINT leaves a trailing newline after an in-flight progress line.
cat > "$TMP_BIN/rqbit" <<'EOF'
#!/usr/bin/env bash
sleep_pid=""
trap 'kill "$sleep_pid" 2>/dev/null || true; exit 130' INT
printf '\033[2m2026-12-01T21:45:10Z\033[0m \033[32m INFO\033[0m \033[2mrqbit\033[0m\033[2m:\033[0m [0]: 12.00%% (1 / 8)\n'
sleep 5 >/dev/null 2>&1 &
sleep_pid=$!
wait "$sleep_pid"
EOF
chmod +x "$TMP_BIN/rqbit"

int_out="$TMP_BIN/int.out"
# Reset SIGINT to SIG_DFL (background `&` in non-interactive shells sets SIG_IGN).
PATH="$TMP_BIN:$PATH" python3 -c '
import os, signal, sys
signal.signal(signal.SIGINT, signal.SIG_DFL)
os.setsid()
os.execvp(sys.argv[1], sys.argv[1:])
' "$RQDL" "magnet:?xt=urn:btih:abc" >"$int_out" </dev/null &
rqdl_pid=$!
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
  [ -s "$int_out" ] && break
  sleep 0.1
done
kill -INT -- "-$rqdl_pid" 2>/dev/null || true
rc=0
wait "$rqdl_pid" || rc=$?
if [ "$rc" -ne 130 ]; then
  printf 'FAIL: expected exit code 130 on SIGINT, got %s\n' "$rc" >&2
  exit 1
fi
raw_int="$(cat "$int_out"; printf 'X')"
expected_int=$'\r\033[K[0]: 12.00% (1 / 8)\nX'
if [ "$raw_int" != "$expected_int" ]; then
  printf 'FAIL: SIGINT did not emit trailing newline after progress line:\n%q\n' "$raw_int" >&2
  exit 1
fi

printf 'rqdl checks passed\n'
