#!/usr/bin/env bash
set -e
if [ -n "${BASH_VERSION:-}" ]; then
  shopt -s expand_aliases
fi
. "$(dirname "$0")/../.bash_aliases"

# Invalid requests must fail before contacting Slurm.
allocated=0
salloc () {
  allocated=1
  allocation_args=("$@")
}
reject () {
  local result=0
  intq "$@" >/dev/null 2>&1 || result=$?
  if [ "$result" -ne 2 ] || [ "$allocated" -ne 0 ]; then
    printf 'FAIL: invalid request reached Slurm or returned %s: intq %s\n' "$result" "$*" >&2
    exit 1
  fi
}
reject
reject '' 3
reject general
reject general 3 2
reject general 0
reject general -1
reject general 1.5
reject general three
reject h100-single 1
reject h100-single 0 3
reject h100-debug 2 0
reject h100-debug 2 1 extra
reject h100-interactive 3
reject h100-interactive 0 3
reject h100-interactive 2 0
reject h100-interactive 2 3 extra
printf 'intq invalid-input checks passed\n'

intq h100-interactive 2 3
expected='--nodes=1 --ntasks-per-node=10 --time=3:00:00 -p h100-interactive -A r00117 --mem=64GB --gpus-per-node=h100:2'
if [ "$allocated" -ne 1 ] || [ "${allocation_args[*]}" != "$expected" ]; then
  printf 'FAIL: unexpected salloc arguments: %s\n' "${allocation_args[*]}" >&2
  exit 1
fi
printf 'intq h100-interactive allocation arguments passed\n'
