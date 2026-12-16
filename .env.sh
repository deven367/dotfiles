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
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$_cc/xdg}"
export UV_CACHE_DIR="${UV_CACHE_DIR:-$_cc/uv}"
export PIP_CACHE_DIR="${PIP_CACHE_DIR:-$_cc/pip}"
export TRITON_CACHE_DIR="${TRITON_CACHE_DIR:-$_cc/triton}"
export TORCHINDUCTOR_CACHE_DIR="${TORCHINDUCTOR_CACHE_DIR:-$_cc/torchinductor}"
export CUDA_CACHE_PATH="${CUDA_CACHE_PATH:-$_cc/cuda}"

export UV_LINK_MODE="${UV_LINK_MODE:-copy}"
export UV_PYTHON_INSTALL_DIR="${UV_PYTHON_INSTALL_DIR:-$HOME/.local/share/uv/python}"
export UV_TOOL_DIR="${UV_TOOL_DIR:-$HOME/.local/share/uv/tools}"
export UV_PROJECT_ENVIRONMENT="${UV_PROJECT_ENVIRONMENT:-.venv-$_cluster}"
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
unset _cluster _cc
