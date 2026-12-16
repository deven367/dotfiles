# Shared environment for Bash, Zsh, and POSIX sh.
# Set scratch paths here. Directory creation belongs in setup.sh.
if [ -n "${_DOTFILES_ENV_LOADING:-}" ]; then
    return 0 2>/dev/null || exit 0
fi

_cluster=${HOME##*/}

if [ -n "${BASH_VERSION:-}" ] && ! declare -F module >/dev/null 2>&1; then
    export _DOTFILES_ENV_LOADING=1
    if [ -n "${SITE_BASH_ENV:-}" ] && [ -r "$SITE_BASH_ENV" ]; then
        . "$SITE_BASH_ENV" >/dev/null 2>&1
    elif [ "$_cluster" = "Quartz" ] && [ -r /usr/share/lmod/lmod/init/bash ]; then
        . /usr/share/lmod/lmod/init/bash >/dev/null 2>&1
    elif [ "$_cluster" = "BigRed200" ] && [ -r /opt/cray/pe/lmod/lmod/init/bash ]; then
        . /opt/cray/pe/lmod/lmod/init/bash >/dev/null 2>&1
    fi
    unset _DOTFILES_ENV_LOADING
fi

_path_prepend_missing() {
    [ -n "$1" ] || return 0
    case ":${PATH:-}:" in
        *":$1:"*) ;;
        *) export PATH="$1${PATH:+:$PATH}" ;;
    esac
}

_path_append_missing() {
    [ -n "$1" ] || return 0
    case ":${PATH:-}:" in
        *":$1:"*) ;;
        *) export PATH="${PATH:+$PATH:}$1" ;;
    esac
}

_path_prepend_missing "$HOME/.local/bin"
_path_append_missing "$HOME/bin"

export HF_HOME="${HF_HOME:-/N/scratch/demistry/.cache/huggingface}"
export TORCH_HOME="${TORCH_HOME:-/N/scratch/demistry/.cache/torch}"

_cc="/N/scratch/demistry/$_cluster/cache"
_lcache="$_cc"
_lpy="$HOME/.local/share/uv/python"
_ltool="$HOME/.local/share/uv/tools"
_lvenv=".venv-$_cluster"
_pydir="$_lpy"
_tooldir="$_ltool"
_venv="$_lvenv"
if [ -n "${SLURM_JOB_ID:-}" ]; then
    _jobtmp="/tmp/${USER:-demistry}-${SLURM_JOB_ID}"
    _cc="$_jobtmp/cache"
    _pydir="$_jobtmp/uv-python"
    _tooldir="$_jobtmp/uv-tools"
    _venv="$_jobtmp/venv"
    for _v in XDG_CACHE_HOME UV_CACHE_DIR PIP_CACHE_DIR TRITON_CACHE_DIR TORCHINDUCTOR_CACHE_DIR CUDA_CACHE_PATH UV_PYTHON_INSTALL_DIR UV_TOOL_DIR UV_TOOL_BIN_DIR UV_PROJECT_ENVIRONMENT; do
        eval "_cur=\${$_v:-}"
        case $_cur in
            "$_jobtmp"/*) ;;
            "/tmp/${USER:-demistry}-"[0-9]*) unset "$_v" ;;
        esac
    done
    unset _v _cur
    if [ "${XDG_CACHE_HOME:-}" = "$_lcache/xdg" ]; then XDG_CACHE_HOME=""; fi
    if [ "${UV_CACHE_DIR:-}" = "$_lcache/uv" ]; then UV_CACHE_DIR=""; fi
    if [ "${PIP_CACHE_DIR:-}" = "$_lcache/pip" ]; then PIP_CACHE_DIR=""; fi
    if [ "${TRITON_CACHE_DIR:-}" = "$_lcache/triton" ]; then TRITON_CACHE_DIR=""; fi
    if [ "${TORCHINDUCTOR_CACHE_DIR:-}" = "$_lcache/torchinductor" ]; then TORCHINDUCTOR_CACHE_DIR=""; fi
    if [ "${CUDA_CACHE_PATH:-}" = "$_lcache/cuda" ]; then CUDA_CACHE_PATH=""; fi
    if [ "${UV_PYTHON_INSTALL_DIR:-}" = "$_lpy" ]; then UV_PYTHON_INSTALL_DIR=""; fi
    if [ "${UV_TOOL_DIR:-}" = "$_ltool" ]; then UV_TOOL_DIR=""; fi
    if [ "${UV_PROJECT_ENVIRONMENT:-}" = "$_lvenv" ]; then UV_PROJECT_ENVIRONMENT=""; fi
    export UV_PYTHON_PREFERENCE="${UV_PYTHON_PREFERENCE:-only-managed}"
    export UV_TOOL_BIN_DIR="${UV_TOOL_BIN_DIR:-$_jobtmp/uv-bin}"
fi
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$_cc/xdg}"
export UV_CACHE_DIR="${UV_CACHE_DIR:-$_cc/uv}"
export PIP_CACHE_DIR="${PIP_CACHE_DIR:-$_cc/pip}"
export TRITON_CACHE_DIR="${TRITON_CACHE_DIR:-$_cc/triton}"
export TORCHINDUCTOR_CACHE_DIR="${TORCHINDUCTOR_CACHE_DIR:-$_cc/torchinductor}"
export CUDA_CACHE_PATH="${CUDA_CACHE_PATH:-$_cc/cuda}"

export UV_LINK_MODE="${UV_LINK_MODE:-copy}"
export UV_PYTHON_INSTALL_DIR="${UV_PYTHON_INSTALL_DIR:-$_pydir}"
export UV_TOOL_DIR="${UV_TOOL_DIR:-$_tooldir}"
export UV_PROJECT_ENVIRONMENT="${UV_PROJECT_ENVIRONMENT:-$_venv}"
export HF_TOKEN_PATH="${HF_TOKEN_PATH:-$HOME/.cache/huggingface/token}"

# Load non-empty keys from ~/.secrets into every shell (interactive + non-interactive)
# without subprocess forks, code execution, or clobbering caller overrides.
if [ -f "$HOME/.secrets" ] && [ -r "$HOME/.secrets" ]; then
    while IFS= read -r _sline || [ -n "$_sline" ]; do
        _sline=${_sline#"${_sline%%[![:blank:]]*}"}
        case $_sline in
            ''|'#'*) continue ;;
            export[[:blank:]]*)
                _sline=${_sline#export}
                _sline=${_sline#"${_sline%%[![:blank:]]*}"}
                ;;
        esac
        case $_sline in
            *=*) ;;
            *) continue ;;
        esac
        _skey=${_sline%%=*}
        case $_skey in
            ''|[!a-zA-Z_]*|*[!a-zA-Z0-9_]*) continue ;;
        esac
        _sval=${_sline#*=}
        _sval=${_sval%"${_sval##*[![:blank:]]}"}
        case $_sval in
            \"*\"|\'*\')
                _sval=${_sval#?}
                _sval=${_sval%?}
                ;;
        esac
        if [ -n "$_sval" ]; then
            eval "_scur=\${$_skey:-}"
            [ -n "$_scur" ] || export "$_skey=$_sval"
        fi
    done < "$HOME/.secrets"
    unset _sline _skey _sval _scur
fi

[ -r "$HOME/.config/shell/host.sh" ] && . "$HOME/.config/shell/host.sh" >/dev/null 2>&1
unset -f _path_prepend_missing _path_append_missing
unset _cluster _cc _lcache _lpy _ltool _lvenv _pydir _tooldir _venv _jobtmp
