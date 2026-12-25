# dotfiles — `luddy` branch

Shell setup for the IU Luddy unified Linux GPU servers `al`, `bl`, `cl`,
and `dl` (zsh, no Slurm). All four share the NFS home `/u/demistry`, so one
install covers every host. Everything in `~` is a symlink into this repo —
edit here, commit, and the live files follow.

## Layout

| Path | Role |
|---|---|
| `setup.sh` | idempotent bootstrap; prompts only on a TTY |
| `.zshenv` | env for every zsh (sources `config/zsh/env.zsh`, exports `BASH_ENV`) |
| `.env.sh` | `BASH_ENV` for non-interactive bash |
| `config/zsh/env.zsh` | **shared environment**: PATH, CUDA, keys, cache dirs |
| `.bash_aliases` | aliases/functions shared by zsh and bash |
| `bin/` | CLI scripts; `~/bin` symlinks here |
| `tests/test_env.sh` | bash/zsh check of `env.zsh` (PATH order, idempotency) |
| `.secrets.example` | template for `~/.secrets` (600) |

## Storage

`/u/demistry` is a 10 GB, backed-up home: configs only. `env.zsh` sets:

- `HF_HOME=/scratch/demistry/.cache/huggingface` — no quota, but purged
  after a month without access (falls back to `/nobackup` if missing).
- `XDG_CACHE_HOME`, `PIP_CACHE_DIR`, `UV_CACHE_DIR`, `TORCH_HOME`,
  `TRITON_CACHE_DIR`, `TORCHINDUCTOR_CACHE_DIR` under host-local
  `/var/tmp/demistry/.cache` (700), plus `UV_LINK_MODE=copy`.
- `PATH`: `~/.local/bin`, `~/bin`, then `/usr/local/cuda-12.8/bin` first.

Keep repos and persistent data in `/nobackup/demistry`.

## Setup

```sh
cd ~ && git clone https://github.com/deven367/dotfiles
git -C dotfiles checkout luddy
bash dotfiles/setup.sh
```

## Secrets policy

- Real API keys go in `~/.secrets` only — this repo is **public**.
- Rotate any key that ever lands in a commit, PR, or issue.
