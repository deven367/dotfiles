# dotfiles

Bash-first shell configuration and command-line tools for Big Red 200.

## Layout

| Path | Role |
|---|---|
| `setup.sh` | Links the configs, backs up existing files, and prepares cache directories |
| `.bash_profile`, `.bashrc` | Bash login and interactive startup |
| `.env.sh` | Shared environment for Bash, Zsh, and POSIX sh |
| `.zshenv`, `.zprofile`, `config/zsh/env.zsh` | Zsh startup and compatibility with the previous environment path |
| `config/shell/host.sh` | Host-specific environment settings |
| `.bash_aliases` | Aliases and functions shared by Bash and Zsh |
| `bin/` | Command-line tools, including `with-secrets` |
| `.secrets.example` | Template for `~/.secrets` |

## First-time setup

```sh
cd ~
git clone --branch bigred200 https://github.com/deven367/dotfiles
./dotfiles/setup.sh --non-interactive
```

Existing regular files and directories are backed up beside their original
paths with a `.pre-dotfiles.bak` suffix. Fill in `~/.secrets` (non-empty keys are loaded automatically by `~/.env.sh`
in both interactive and non-interactive shells without exporting empty entries;
use `SECRETS_FILE=... with-secrets <cmd>` for alternate secret files).
`.env.sh` sets `UV_PROJECT_ENVIRONMENT=.venv-BigRed200` on login nodes so checkouts on shared
storage do not share virtualenvs across clusters (existing `.venv` directories
remain untouched). Inside Slurm jobs (`SLURM_JOB_ID` set), `.env.sh` automatically routes
small-file caches, `UV_PYTHON_INSTALL_DIR`, `UV_TOOL_DIR`, and `UV_PROJECT_ENVIRONMENT` to
`/tmp/$USER-$SLURM_JOB_ID` with `UV_PYTHON_PREFERENCE=only-managed` (one project per job;
run `tmp-venv` in interactive shells, and add a `/tmp` cleanup trap in batch scripts).
Open a new shell to pick up the linked configuration.

## Secrets policy

- Real API keys go in `~/.secrets` only — this repo is **public**.
- `~/.secrets` is git-ignored and 600-perm; `.secrets.example` is the committed template.
- Rotate any key that ever lands in a commit, PR, or issue.
