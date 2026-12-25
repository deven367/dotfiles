# ~/.config/zsh/env.zsh — shared environment for zsh and bash.
#
# Sourced from:
#   ~/.zshenv   — every zsh (login, interactive, scripts)
#   ~/.env.sh   — non-interactive bash (BASH_ENV)
#   ~/.bashrc   — interactive bash (block added by setup.sh)
#
# POSIX-compatible and idempotent: safe to source repeatedly.
# luddy: IU Luddy unified Linux GPU servers al/bl/cl/dl (Ubuntu, no Slurm).
# /u/demistry is a 10 GB, backed-up NFS home shared by all four hosts, so
# large data and caches live elsewhere:
#   /scratch/demistry  — NFS, no quota, purged after 1 month without access
#   /nobackup/demistry — NFS, 196 GB quota, repos and persistent data
#   /var/tmp/demistry  — host-local fast disk, per-host caches (chmod 700)
_path_prepend() {
  case ":$PATH:" in
    *":$1:"*) ;;
    *) export PATH="$1${PATH:+:$PATH}" ;;
  esac
}
# --- API keys (chmod 600, never commit) ---
[ -r "$HOME/.secrets" ] && . "$HOME/.secrets"
# --- rust toolchain ---
[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
# --- CUDA toolkit (nvcc) ---
if [ -d /usr/local/cuda-12.8/bin ]; then
  _path_prepend /usr/local/cuda-12.8/bin
elif [ -d /usr/local/cuda/bin ]; then
  _path_prepend /usr/local/cuda/bin
fi
# --- user bins (prepended so user-installed uv/hf/rg/fd win) ---
_path_prepend "$HOME/bin"
_path_prepend "$HOME/.local/bin"
# --- Hugging Face cache: /scratch (no quota, 1-month purge), else /nobackup ---
if [ -d /scratch/demistry ] && [ -w /scratch/demistry ]; then
  [ -d /scratch/demistry/.cache/huggingface ] || mkdir -p /scratch/demistry/.cache/huggingface 2>/dev/null
  export HF_HOME=/scratch/demistry/.cache/huggingface
elif [ -d /nobackup/demistry ] && [ -w /nobackup/demistry ]; then
  [ -d /nobackup/demistry/.cache/huggingface ] || mkdir -p /nobackup/demistry/.cache/huggingface 2>/dev/null
  export HF_HOME=/nobackup/demistry/.cache/huggingface
fi
# --- host-local caches on /var/tmp (multi-user host: private 700 dir) ---
# Only used when the dir is ours and not a symlink, so another user cannot
# pre-create it. UV_LINK_MODE=copy: the cache is cross-device from /nobackup.
_vt=/var/tmp/demistry
if [ ! -e "$_vt" ] && [ -w /var/tmp ]; then
  (umask 077 && mkdir -p "$_vt/.cache") 2>/dev/null
fi
if [ -d "$_vt" ] && [ ! -L "$_vt" ] && [ -O "$_vt" ]; then
  chmod 700 "$_vt" 2>/dev/null
  [ -d "$_vt/.cache" ] || (umask 077 && mkdir -p "$_vt/.cache") 2>/dev/null
  export XDG_CACHE_HOME="$_vt/.cache"
  export PIP_CACHE_DIR="$_vt/.cache/pip"
  export UV_CACHE_DIR="$_vt/.cache/uv"
  export TORCH_HOME="$_vt/.cache/torch"
  export TRITON_CACHE_DIR="$_vt/.cache/triton"
  export TORCHINDUCTOR_CACHE_DIR="$_vt/.cache/torchinductor"
  export UV_LINK_MODE=copy
fi
unset _vt
# --- llama.cpp runtime libs (idempotent; nested shells re-source env.zsh) ---
if [ -d "$HOME/llama.cpp/build" ]; then
  case ":$LD_LIBRARY_PATH:" in
    *":$HOME/llama.cpp/build:"*) ;;
    *) export LD_LIBRARY_PATH="$HOME/llama.cpp/build${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ;;
  esac
fi
