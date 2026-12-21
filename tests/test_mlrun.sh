#!/usr/bin/env bash
# Dry-run checks for bin/mlrun; never contacts Slurm. Run: bash tests/test_mlrun.sh
set -eu
MLRUN="$(cd "$(dirname "$0")/.." && pwd)/bin/mlrun"
tmp=$(mktemp -d) && trap 'rm -rf "$tmp"' EXIT
tmp=$(cd "$tmp" && pwd -P)
mkdir -p "$tmp/proj/src/deep" "$tmp/proj/inner" "$tmp/empty"
touch "$tmp/proj/uv.lock" "$tmp/proj/inner/uv.lock"

out="" rc=0
m () {  # m <cluster> <cwd> [env...] -- <mlrun args...>
  local cluster=$1 dir=$2; shift 2
  local env=()
  while [ "$1" != -- ]; do env+=("$1"); shift; done; shift
  rc=0
  out=$(cd "$dir" && env -u SLURM_JOB_ID -u SLURMD_NODENAME MLRUN_ARGS= \
    MLRUN_CLUSTER="$cluster" ${env[@]+"${env[@]}"} "${BASH:-bash}" "$MLRUN" "$@" 2>&1) || rc=$?
}
has () { case $out in *"$1"*) ;; *) printf 'FAIL: expected %q in:\n%s\n' "$1" "$out" >&2; exit 1 ;; esac; }
lacks () { case $out in *"$1"*) printf 'FAIL: unexpected %q in:\n%s\n' "$1" "$out" >&2; exit 1 ;; esac; }
code () { [ "$rc" -eq "$1" ] || { printf 'FAIL: rc=%s, want %s:\n%s\n' "$rc" "$1" "$out" >&2; exit 1; }; }

p="$tmp/proj"
m local "$p" -- --help; code 0; has "Usage: mlrun"; has "--project <dir>"; has "--dev"
m local "$p" -- --dry-run python x.py; code 0; has "uv run --project $p python x.py"
m lair "$p" -- --dry-run python x.py; code 0
has "srun -A cogneuroai --gres=gpu:L40S:1 -c 8"; has "--_in-job --project $p -- python x.py"
m lair "$p" -- --dry-run --gpu H100:1 python x.py; has "--gres=gpu:H100:1"; lacks L40S
m quartz "$p" -- --dry-run python x.py; has "-A r00117 -p h100-debug --gpus-per-node=1"
m bigred200 "$p" -- --dry-run python x.py; has "-A r00117 -p gpu-debug --gpus-per-node=1"
m lair "$p" -- --dry-run --batch --no-gpu python x.py
has "sbatch -A cogneuroai -c 8"; has "logs/mlrun-%j.out"; has "#!/bin/bash"; lacks gres
has "--project $p --no-gpu -- python x.py"
m quartz "$p" -- --dry-run --dev python x.py; has "--project $p --dev -- python x.py"
m lair "$p" SLURM_JOB_ID=1 USER=u -- --dry-run --dev python x.py
has "-dev cache=/scratch/local/u/.cache"; has "uv sync --frozen --project $p"
m lair "$p" SLURM_JOB_ID=1 USER=u -- --dry-run python x.py
lacks "-dev cache="; has "uv sync --frozen --no-dev --project $p"
m lair "$p/src/deep" -- --dry-run python x.py; code 0; has "--_in-job --project $p -- python x.py"
m local "$p" -- --dry-run --project "$p/inner" python x.py; has "uv run --project $p/inner python"
m local "$tmp/empty" -- --dry-run python x.py; code 2; has "no uv.lock found in"
m local "$p" -- --dry-run --project "$tmp/empty" python; code 2; has "no uv.lock in"
m local "$p" -- --bogus python; code 2
printf 'mlrun dry-run checks passed\n'
