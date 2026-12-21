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
  out=$(cd "$dir" && env -u SLURM_JOB_ID -u SLURMD_NODENAME -u MLRUN_DISABLE MLRUN_ARGS= \
    MLRUN_CLUSTER="$cluster" ${env[@]+"${env[@]}"} "${BASH:-bash}" "${EXE:-$MLRUN}" "$@" 2>&1) || rc=$?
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

# MLRUN_DISABLE=1: exec as-is, no uv.lock needed
m lair "$tmp/empty" MLRUN_DISABLE=1 -- --dry-run python "a b"; code 0; has 'python a\ b'; lacks srun
m lair "$tmp/empty" MLRUN_DISABLE=1 -- echo bypassed; code 0; has bypassed; lacks srun

# --clean with a command: forwarded into the job, venv wiped before uv sync
m lair "$p" -- --dry-run --clean python x.py; has "--_in-job --project $p --clean -- python x.py"
m lair "$p" SLURM_JOB_ID=1 USER=u -- --dry-run --clean python x.py
has "would remove /scratch/local/u/venvs/proj-"; has ".lock"; has "uv sync --frozen"
# --clean alone
m lair "$p" MLRUN_ARGS=--nodelist=lair-g5 -- --dry-run --dev --clean; code 0
has "srun -A cogneuroai -c 1 --mem=1G -t 0:05:00 --nodelist=lair-g5 "
has "--_in-job --project $p --clean --dev"; lacks gres
m lair "$p" SLURM_JOB_ID=1 USER=u -- --dry-run --clean; code 0
has "would remove /scratch/local/u/venvs/proj-"; lacks "uv sync"
m quartz "$p" -- --clean; code 0; has "removed when each job exits"
m bigred200 "$p" SLURM_JOB_ID=1 -- --clean; code 0; has "removed when each job exits"
mkdir "$p/.venv"
m local "$p" -- --dry-run --clean; code 0; has "would remove $p/.venv"; [ -d "$p/.venv" ]
m local "$p" -- --clean; code 0; has "removed $p/.venv"; [ ! -e "$p/.venv" ] || { echo "FAIL: .venv kept" >&2; exit 1; }
m local "$p" -- --clean; code 0; has "$p/.venv not found"

# --clean-all: no uv.lock needed
m lair "$tmp/empty" MLRUN_ARGS=--nodelist=lair-g5 -- --dry-run --clean-all; code 0
has "srun -A cogneuroai -c 1 --mem=1G -t 0:05:00 --nodelist=lair-g5 "; has "--_in-job --clean-all"
m lair "$tmp/empty" SLURM_JOB_ID=1 USER=u -- --dry-run --clean-all; code 0
has "would remove /scratch/local/u/venvs"
for c in quartz bigred200 local; do m $c "$tmp/empty" -- --clean-all; code 0; has "does nothing"; done

# --remove: preview by default, real git rm in a throwaway repo with --yes
r="$tmp/repo"
mkdir -p "$r/bin" "$r/tests" "$tmp/loose"
cp "$MLRUN" "$r/bin/mlrun"; cp "$0" "$r/tests/test_mlrun.sh"; echo keep >"$r/keep.txt"
g () { git -C "$r" -c user.name=t -c user.email=t@t "$@"; }
git init -q "$r" && g add . && g commit -qm init
EXE="$r/bin/mlrun" m local "$tmp/empty" -- --remove; code 0
has "rm -f -q bin/mlrun"; has "rm -f -q tests/test_mlrun.sh"; has "Re-run with --remove --yes to execute."
EXE="$r/bin/mlrun" m local "$tmp/empty" -- --uninstall --yes --dry-run; code 0; has "Re-run with"
[ -f "$r/bin/mlrun" ] && [ -f "$r/tests/test_mlrun.sh" ] || { echo "FAIL: preview deleted files" >&2; exit 1; }
EXE="$r/bin/mlrun" m local "$tmp/empty" -- --remove --yes; code 0; lacks "Re-run with"
has 'commit -m Remove\ mlrun -- bin/mlrun tests/test_mlrun.sh'
has "git -C ~/agent-config revert 7ed4cc8 && make -C ~/agent-config install"
out=$(g status --porcelain); [ "$out" = "D  bin/mlrun
D  tests/test_mlrun.sh" ] || { printf 'FAIL: git status:\n%s\n' "$out" >&2; exit 1; }
[ "$(cat "$r/keep.txt")" = keep ] || { echo "FAIL: keep.txt touched" >&2; exit 1; }
cp "$MLRUN" "$tmp/loose/mlrun"
EXE="$tmp/loose/mlrun" m local "$tmp/empty" -- --remove --yes; code 0; has "rm -f $tmp/loose/mlrun"
[ ! -e "$tmp/loose/mlrun" ] || { echo "FAIL: loose copy kept" >&2; exit 1; }
printf 'mlrun dry-run checks passed\n'
