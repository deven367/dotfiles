#!/usr/bin/env bash
# Checks config/zsh/env.zsh in bash and zsh: PATH order, idempotency, no
# output. Uses a throwaway HOME; never touches GPUs. Run: bash tests/test_env.sh
set -eu
ENV="$(cd "$(dirname "$0")/.." && pwd)/config/zsh/env.zsh"
tmp=$(mktemp -d) && trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/.local/bin" "$tmp/bin"
fail () { printf 'FAIL (%s): %s\n' "$1" "$2" >&2; exit 1; }
script='. "$1"; p1=$PATH; . "$1"; [ "$PATH" = "$p1" ] || echo DUP; printf "%s\n" "$PATH"'
for sh in bash zsh; do
  command -v "$sh" >/dev/null || { echo "skip $sh (not installed)"; continue; }
  out=$(env -i HOME="$tmp" PATH=/usr/bin:/bin "$sh" -c "$script" _ "$ENV" 2>&1)
  case $out in *DUP*) fail "$sh" "PATH grew on re-source: $out" ;; esac
  case $out in "$tmp/.local/bin:$tmp/bin:"*) ;; *) fail "$sh" "user bins not first: $out" ;; esac
  [ "$(printf '%s\n' "$out" | wc -l)" -eq 1 ] || fail "$sh" "unexpected output: $out"
done
echo "env.zsh checks passed"
