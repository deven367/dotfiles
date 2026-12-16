#!/usr/bin/env bash
set -euo pipefail

repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
tmp_dir=$(mktemp -d)
trap 'rm -rf -- "$tmp_dir"' EXIT
test_path=/usr/bin:/bin
bash_exe=$(command -v bash)
sh_exe=$(command -v sh)
test_home="$tmp_dir/Quartz"
mkdir -p "$test_home/.local/bin" "$test_home/.ssh" "$tmp_dir/BigRed200"
: > "$test_home/.ssh/id_rsa"

fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}

run_clean() {
    env -i HOME="$test_home" USER="${USER:-testuser}" PATH="$test_path" SITE_BASH_ENV=/dev/null TERM=xterm "$@"
}

check_quiet() {
    local label=$1
    shift
    if ! run_clean "$@" >"$tmp_dir/stdout" 2>"$tmp_dir/stderr" ||
        [[ -s "$tmp_dir/stdout" || -s "$tmp_dir/stderr" ]]; then
        cat "$tmp_dir/stdout" "$tmp_dir/stderr" >&2
        fail "$label"
    fi
    printf '%s: 0 B stdout, 0 B stderr\n' "$label"
}

ln -s "$repo_dir/.env.sh" "$test_home/.env.sh"
check_quiet '.env.sh in bash' "$bash_exe" --noprofile --norc -eu -c '. "$HOME/.env.sh"'
check_quiet '.env.sh in sh' "$sh_exe" -eu -c '. "$HOME/.env.sh"'
if zsh_exe=$(command -v zsh); then
    check_quiet '.env.sh in zsh' "$zsh_exe" -feu -c '. "$HOME/.env.sh"'
else
    printf 'SKIP: zsh is unavailable\n'
fi

if grep -nF -e '$(' -e '`' "$repo_dir/.env.sh"; then
    fail '.env.sh contains a command substitution'
fi
if grep -nF '/N/scratch' "$repo_dir/.env.sh" |
    grep -Ev '^[0-9]+:(export (HF_HOME|TORCH_HOME)=|_cc=)'; then
    fail '.env.sh accesses /N/scratch'
fi
printf '.env.sh has no command substitutions or scratch filesystem calls\n'

cat > "$tmp_dir/lmod.bash" <<'MOCK'
mock_lmod_loaded=yes
module() { :; }
printf 'mock Lmod stdout\n'
printf 'mock Lmod stderr\n' >&2
MOCK
check_quiet 'BASH_ENV chains site Lmod when module is undefined' \
    env BASH_ENV="$test_home/.env.sh" SITE_BASH_ENV="$tmp_dir/lmod.bash" "$bash_exe" -eu -c '
        test "$mock_lmod_loaded" = yes
        declare -F module >/dev/null
    '
check_quiet '.env.sh skips site Lmod when module already exists' \
    env SITE_BASH_ENV="$tmp_dir/lmod.bash" "$bash_exe" -eu -c '
        module() { :; }
        . "$HOME/.env.sh"
        test -z "${mock_lmod_loaded+x}"
    '

check_quiet 'BASH_ENV preserves venv precedence and caller cache overrides' \
    env BASH_ENV="$test_home/.env.sh" \
        PATH="$test_home/project/.venv/bin:$test_home/.local/bin:$test_path" \
        HF_HOME=/tmp/hf-override UV_CACHE_DIR=/tmp/uv-override "$bash_exe" -eu -c '
        expected_path="$HOME/project/.venv/bin:$HOME/.local/bin:/usr/bin:/bin:$HOME/bin"
        test "$PATH" = "$expected_path"
        . "$HOME/.env.sh"
        test "$PATH" = "$expected_path"
        test "$HF_HOME" = /tmp/hf-override
        test "$UV_CACHE_DIR" = /tmp/uv-override
    '
check_quiet '.env.sh handles an unset PATH without empty entries' \
    "$sh_exe" -eu -c '
        unset PATH
        . "$HOME/.env.sh"
        test "$PATH" = "$HOME/.local/bin:$HOME/bin"
    '

for cluster in Quartz BigRed200; do
    check_quiet "$cluster cache defaults" \
        env HOME="$tmp_dir/$cluster" "$sh_exe" -eu -c '
            . "$1/.env.sh"
            scratch=/N/scratch/demistry
            cache="$scratch/$2/cache"
            test "$HF_HOME" = "$scratch/.cache/huggingface"
            test "$TORCH_HOME" = "$scratch/.cache/torch"
            test "$XDG_CACHE_HOME" = "$cache/xdg"
            test "$UV_CACHE_DIR" = "$cache/uv"
            test "$PIP_CACHE_DIR" = "$cache/pip"
            test "$TRITON_CACHE_DIR" = "$cache/triton"
            test "$TORCHINDUCTOR_CACHE_DIR" = "$cache/torchinductor"
            test "$CUDA_CACHE_PATH" = "$cache/cuda"
            test "$UV_LINK_MODE" = copy
            test -z "${UV_PYTHON_PREFERENCE+x}"
            test "$UV_PYTHON_INSTALL_DIR" = "$HOME/.local/share/uv/python"
            test "$UV_TOOL_DIR" = "$HOME/.local/share/uv/tools"
            test "$UV_PROJECT_ENVIRONMENT" = ".venv-$2"
            test "$HF_TOKEN_PATH" = "$HOME/.cache/huggingface/token"
            test -z "${TMPDIR+x}${_cluster+x}${_cc+x}${_lcache+x}${_lpy+x}${_ltool+x}${_lvenv+x}${_pydir+x}${_tooldir+x}${_venv+x}${_jobtmp+x}${_v+x}${_cur+x}"
        ' sh "$repo_dir" "$cluster"

    check_quiet "$cluster SLURM_JOB_ID routes small-file caches and venv to /tmp (including inherited login env)" \
        env HOME="$tmp_dir/$cluster" USER=demistry "$sh_exe" -eu -c '
            # Simulate login-node env inherited via Slurm --export=ALL
            . "$1/.env.sh"
            export SLURM_JOB_ID=12345
            . "$1/.env.sh"
            scratch=/N/scratch/demistry
            jobtmp=/tmp/demistry-12345
            test "$HF_HOME" = "$scratch/.cache/huggingface"
            test "$TORCH_HOME" = "$scratch/.cache/torch"
            test "$XDG_CACHE_HOME" = "$jobtmp/cache/xdg"
            test "$UV_CACHE_DIR" = "$jobtmp/cache/uv"
            test "$PIP_CACHE_DIR" = "$jobtmp/cache/pip"
            test "$TRITON_CACHE_DIR" = "$jobtmp/cache/triton"
            test "$TORCHINDUCTOR_CACHE_DIR" = "$jobtmp/cache/torchinductor"
            test "$CUDA_CACHE_PATH" = "$jobtmp/cache/cuda"
            test "$UV_PYTHON_PREFERENCE" = only-managed
            test "$UV_PYTHON_INSTALL_DIR" = "$jobtmp/uv-python"
            test "$UV_TOOL_DIR" = "$jobtmp/uv-tools"
            test "$UV_TOOL_BIN_DIR" = "$jobtmp/uv-bin"
            test "$UV_PROJECT_ENVIRONMENT" = "$jobtmp/venv"
            test -z "${_cluster+x}${_cc+x}${_lcache+x}${_lpy+x}${_ltool+x}${_lvenv+x}${_pydir+x}${_tooldir+x}${_venv+x}${_jobtmp+x}${_v+x}${_cur+x}"
        ' sh "$repo_dir" "$cluster"

    check_quiet "$cluster nested SLURM_JOB_ID 111 -> 222 resets old job paths but keeps current-job and custom paths" \
        env HOME="$tmp_dir/$cluster" USER=demistry SLURM_JOB_ID=111 "$sh_exe" -eu -c '
            . "$1/.env.sh"
            export SLURM_JOB_ID=222
            export UV_CACHE_DIR=/tmp/custom-override
            . "$1/.env.sh"
            jobtmp=/tmp/demistry-222
            test "$UV_CACHE_DIR" = /tmp/custom-override
            test "$TRITON_CACHE_DIR" = "$jobtmp/cache/triton"
            test "$UV_PYTHON_INSTALL_DIR" = "$jobtmp/uv-python"
            test "$UV_TOOL_DIR" = "$jobtmp/uv-tools"
            test "$UV_TOOL_BIN_DIR" = "$jobtmp/uv-bin"
            test "$UV_PROJECT_ENVIRONMENT" = "$jobtmp/venv"
            # Current-job tmp-venv subpaths stay intact on re-source
            export UV_PROJECT_ENVIRONMENT="$jobtmp/sh-999/venv"
            . "$1/.env.sh"
            test "$UV_PROJECT_ENVIRONMENT" = "$jobtmp/sh-999/venv"
        ' sh "$repo_dir" "$cluster"

    check_quiet "$cluster SLURM_JOB_ID still preserves explicit caller overrides" \
        env HOME="$tmp_dir/$cluster" USER=demistry SLURM_JOB_ID=12345 \
            UV_CACHE_DIR=/tmp/custom-uv UV_PROJECT_ENVIRONMENT=/tmp/custom-venv \
            UV_PYTHON_PREFERENCE=system "$sh_exe" -eu -c '
            . "$1/.env.sh"
            test "$UV_CACHE_DIR" = /tmp/custom-uv
            test "$UV_PROJECT_ENVIRONMENT" = /tmp/custom-venv
            test "$UV_PYTHON_PREFERENCE" = system
            test "$TRITON_CACHE_DIR" = /tmp/demistry-12345/cache/triton
        ' sh "$repo_dir" "$cluster"
done

"$bash_exe" -n "$repo_dir/.bash_aliases" || fail '.bash_aliases failed bash -n'
if [ -n "${zsh_exe:-}" ]; then
    "$zsh_exe" -n "$repo_dir/.bash_aliases" || fail '.bash_aliases failed zsh -n'
fi

# Behavioral tests for tmp-venv (bash, plus zsh when available)
mkdir -p "$tmp_dir/stub-bin" "$tmp_dir/stub-proj" "$tmp_dir/stub-empty"
cat > "$tmp_dir/stub-bin/uv" <<'STUBUV'
#!/bin/sh
if [ "${1:-}" = venv ] && [ -x "$UV_PROJECT_ENVIRONMENT/bin/python" ]; then
    exit 2
fi
mkdir -p "$UV_PROJECT_ENVIRONMENT/bin"
printf '#!/bin/sh\n' > "$UV_PROJECT_ENVIRONMENT/bin/python"
chmod +x "$UV_PROJECT_ENVIRONMENT/bin/python"
printf 'export VIRTUAL_ENV="%s"\nexport STUB_ACTIVATED=yes\n' "$UV_PROJECT_ENVIRONMENT" > "$UV_PROJECT_ENVIRONMENT/bin/activate"
STUBUV
chmod +x "$tmp_dir/stub-bin/uv"
: > "$tmp_dir/stub-proj/pyproject.toml"
: > "$tmp_dir/stub-proj/uv.lock"

test_tmp_venv_in_shell() {
    local shell_name=$1 shell_exe=$2 setup_cmd=$3
    local job_id="tv$$"
    local job_root="/tmp/tvenvtest-${job_id}"
    rm -rf -- "$job_root"
    trap 'rm -rf -- "'"$job_root"'"' RETURN

    # 1) Rejects running without SLURM_JOB_ID
    if run_clean env USER=tvenvtest PATH="$tmp_dir/stub-bin:$test_path" "$shell_exe" -c "
        $setup_cmd
        . \"$repo_dir/.bash_aliases\"
        tmp-venv
    " >/dev/null 2>&1; then
        fail "tmp-venv ($shell_name) succeeded without SLURM_JOB_ID"
    fi

    # 2) Survives function return, cleans up on shell exit, and tolerates rerun outside project
    local out_root
    out_root=$(run_clean env USER=tvenvtest SLURM_JOB_ID="$job_id" PATH="$tmp_dir/stub-bin:$test_path" "$shell_exe" -eu -c "
        $setup_cmd
        . \"$repo_dir/.bash_aliases\"
        cd \"$tmp_dir/stub-proj\"
        tmp-venv --locked
        test \"\$STUB_ACTIVATED\" = yes
        test \"\$UV_LINK_MODE\" = hardlink
        test -d \"\$VIRTUAL_ENV\"
        cd \"$tmp_dir/stub-empty\"
        tmp-venv 2>/dev/null
        tmp-venv 2>/dev/null
        test -x \"\$VIRTUAL_ENV/bin/python\"
        printf '%s\n' \"\${UV_PROJECT_ENVIRONMENT%/venv}\"
    ")
    [[ -n "$out_root" && ! -e "$out_root" ]] || fail "tmp-venv ($shell_name) did not clean up $out_root on exit"

    # 3) Second shell exiting inside same job leaves first shell's venv intact
    run_clean env USER=tvenvtest SLURM_JOB_ID="$job_id" PATH="$tmp_dir/stub-bin:$test_path" "$shell_exe" -eu -c "
        $setup_cmd
        . \"$repo_dir/.bash_aliases\"
        cd \"$tmp_dir/stub-proj\"
        tmp-venv
        first_venv=\"\$VIRTUAL_ENV\"
        \"$shell_exe\" -eu -c '
            $setup_cmd
            . \"$repo_dir/.bash_aliases\"
            cd \"$tmp_dir/stub-proj\"
            tmp-venv
            test -d \"\$VIRTUAL_ENV\"
        '
        test -d \"\$first_venv\"
    " || fail "tmp-venv ($shell_name) second shell clobbered first shell venv"
    rm -rf -- "$job_root"
    printf 'tmp-venv behavioral checks (%s): ok\n' "$shell_name"
}

test_tmp_venv_in_shell bash "$bash_exe" 'shopt -s expand_aliases'
if [ -n "${zsh_exe:-}" ]; then
    test_tmp_venv_in_shell zsh "$zsh_exe" 'setopt aliases'
fi

ln -s "$repo_dir/.bashrc" "$test_home/.bashrc"
ln -s "$repo_dir/.bash_profile" "$test_home/.bash_profile"
ln -s "$repo_dir/.bash_aliases" "$test_home/.bash_aliases"
printf 'interactive_count=$(( ${interactive_count:-0} + 1 ))\n' > "$test_home/.bashrc.local"
printf 'export LOADED_SECRET="from-file"\nEMPTY_SECRET=""\nEMPTY_SECRET2=\n' > "$test_home/.secrets"
printf 'export UNEXPECTED_MODULES=yes\n' > "$test_home/.modules"
cat > "$test_home/.local/bin/zoxide" <<'MOCK'
#!/bin/sh
[ "$#" -eq 2 ] && [ "$1" = init ] && [ "$2" = bash ] || exit 2
printf '%s\n' 'zoxide_count=$(( ${zoxide_count:-0} + 1 ))'
MOCK
chmod +x "$test_home/.local/bin/zoxide"

# Recursion guard: subprocess-spawning SITE_BASH_ENV and self-pointing alias.
cat > "$tmp_dir/spawn.bash" <<'MOCK'
bash -c 'true'
module() { :; }
MOCK
check_quiet '.env.sh prevents recursion from subprocess-spawning SITE_BASH_ENV' \
    env BASH_ENV="$test_home/.env.sh" SITE_BASH_ENV="$tmp_dir/spawn.bash" "$bash_exe" -eu -c '
        declare -F module >/dev/null
        test -z "${_DOTFILES_ENV_LOADING+x}"
    '
check_quiet '.env.sh prevents recursion when SITE_BASH_ENV points to .env.sh' \
    env SITE_BASH_ENV="$test_home/./.env.sh" "$bash_exe" --noprofile --norc -eu -c '
        . "$HOME/.env.sh"
        test -z "${_DOTFILES_ENV_LOADING+x}"
    '

# Note: do not pass -u here because stock RHEL8 /etc/bashrc reads $BASHRCSOURCED unguarded.
check_quiet '.bashrc prepares non-interactive Bash without interactive init' \
    "$bash_exe" --noprofile --norc -e -c '
        BASH_ENV=$1
        . "$HOME/.bashrc"
        test "$BASH_ENV" = "$HOME/.env.sh"
        test -n "${SITE_BASH_ENV:-}"
        declare -F module >/dev/null
        test -z "${__RC_DONE+x}${interactive_count+x}${zoxide_count+x}"
        test "$LOADED_SECRET" = from-file
        test -z "${EMPTY_SECRET+x}${EMPTY_SECRET2+x}${UNEXPECTED_MODULES+x}"
    ' bash "$tmp_dir/lmod.bash"

if ! run_clean "$bash_exe" --noprofile --norc -ic '
    . "$HOME/.bashrc"
    . "$HOME/.bash_profile"
    [[ $__RC_DONE == 1 && $interactive_count == 1 && $zoxide_count == 1 ]] &&
        . "$HOME/.bashrc" &&
        [[ $interactive_count == 2 ]] &&
        alias jobs >/dev/null &&
        [[ $LOADED_SECRET == from-file && -z ${EMPTY_SECRET+x}${EMPTY_SECRET2+x}${UNEXPECTED_MODULES+x} ]] &&
        bash -c '\''test -z "${__RC_DONE+x}"'\''
' </dev/null >"$tmp_dir/interactive.log" 2>&1; then
    cat "$tmp_dir/interactive.log" >&2
    fail 'interactive Bash init, double-source guard, or manual reload'
fi
printf '.bashrc interactive init runs once on login double-source and allows manual reload\n'
check_quiet '.env.sh loads non-empty secrets, skips empty ones, and respects caller overrides' \
    env LOADED_SECRET=caller-override "$sh_exe" -eu -c '
        . "$HOME/.env.sh"
        test "$LOADED_SECRET" = caller-override
        test -z "${EMPTY_SECRET+x}${EMPTY_SECRET2+x}${_sline+x}${_skey+x}${_sval+x}${_scur+x}"
    '

secret_wrapper="$repo_dir/bin/with-secrets"
if run_clean "$secret_wrapper" >"$tmp_dir/stdout" 2>"$tmp_dir/stderr"; then
    fail 'with-secrets accepted a missing command'
else
    [[ $? -eq 2 && ! -s "$tmp_dir/stdout" ]] || fail 'with-secrets usage status'
    grep -Fx 'Usage: with-secrets <cmd> [args...]' "$tmp_dir/stderr" >/dev/null
fi

cat > "$tmp_dir/secrets" <<'SECRETS'
  # comment

PLAIN=hello
SINGLE='single quoted # value'
DOUBLE="double quoted = value"
  export PREFIXED="with spaces"
TRAILING="trimmed"   
EMPTY=
EMPTY2=""
EMPTY3=''
MALFORMED-KEY=ignored
123=ignored
SECRETS
printf 'CRLF_KEY="crlf val"\r\n' >> "$tmp_dir/secrets"
printf '%s' 'LITERAL=$(printf executed) & \backslash' >> "$tmp_dir/secrets"
run_clean env SECRETS_FILE="$tmp_dir/secrets" "$secret_wrapper" "$sh_exe" -eu -c '
    test "$PLAIN" = hello
    test "$SINGLE" = "single quoted # value"
    test "$DOUBLE" = "double quoted = value"
    test "$PREFIXED" = "with spaces"
    test "$TRAILING" = trimmed
    test "$CRLF_KEY" = "crlf val"
    test "$LITERAL" = "$1"
    test "$2" = "second argument"
    test -z "${EMPTY+x}${EMPTY2+x}${EMPTY3+x}${LOADED_SECRET+x}"
' sh '$(printf executed) & \backslash' 'second argument' 2>"$tmp_dir/with-secrets.err"
grep -F 'with-secrets: skipping line' "$tmp_dir/with-secrets.err" >/dev/null ||
    fail 'with-secrets did not warn on malformed lines'
if run_clean env SECRETS_FILE="$tmp_dir/does-not-exist" "$secret_wrapper" true 2>/dev/null; then
    fail 'with-secrets allowed missing explicit SECRETS_FILE'
fi
if run_clean env SECRETS_FILE="$tmp_dir" "$secret_wrapper" true 2>/dev/null; then
    fail 'with-secrets allowed directory SECRETS_FILE'
fi
check_quiet 'with-secrets uses the default file and executes the command' \
    "$secret_wrapper" "$sh_exe" -eu -c 'test "$LOADED_SECRET" = from-file && test -z "${EMPTY_SECRET+x}"'
printf 'with-secrets handles quoted, CR/trailing-space, empty, missing, and literal values\n'

# Use a non-cluster home name so this test never writes to real scratch.
test_home="$tmp_dir/setup-home"
mkdir -p "$test_home/bin"
printf 'original bashrc\n' > "$test_home/.bashrc"
printf 'original utility\n' > "$test_home/bin/existing-tool"
run_clean "$repo_dir/setup.sh" --non-interactive </dev/null
grep -Fx 'original bashrc' "$test_home/.bashrc.pre-dotfiles.bak" >/dev/null
grep -Fx 'original utility' "$test_home/bin.pre-dotfiles.bak/existing-tool" >/dev/null
cmp "$repo_dir/.secrets.example" "$test_home/.secrets"
[[ $(stat -c '%a' "$test_home/.secrets") == 600 ]] || fail '.secrets mode'
[[ $(stat -c '%a' "$test_home/.cache/huggingface") == 700 ]] || fail 'Hugging Face token directory mode'
printf 'keep existing secrets\n' > "$test_home/.secrets"
chmod 644 "$test_home/.secrets"
run_clean "$repo_dir/setup.sh" --non-interactive </dev/null
[[ $(stat -c '%a' "$test_home/.secrets") == 600 ]] || fail 'setup did not tighten existing .secrets mode'
for file in .bashrc .bash_profile .env.sh .zshenv .zprofile .bash_aliases bin; do
    [[ -L "$test_home/$file" && $(readlink "$test_home/$file") == "$repo_dir/$file" ]] ||
        fail "setup did not link $file"
done
for file in zsh/env.zsh shell/host.sh; do
    [[ -L "$test_home/.config/$file" && $(readlink "$test_home/.config/$file") == "$repo_dir/config/$file" ]] ||
        fail "setup did not link .config/$file"
done
grep -Fx 'keep existing secrets' "$test_home/.secrets" >/dev/null
[[ ! -e "$test_home/.bashrc.pre-dotfiles.bak.1" ]] || fail 'setup created an extra backup'
grep -Fx 'original bashrc' "$test_home/.bashrc.pre-dotfiles.bak" >/dev/null
# Same-file guard: symlinked ~/.config/zsh pointing directly at repo must not corrupt repo.
rm -rf "$test_home/.config/zsh"
ln -s "$repo_dir/config/zsh" "$test_home/.config/zsh"
run_clean "$repo_dir/setup.sh" --non-interactive </dev/null
[[ -f "$repo_dir/config/zsh/env.zsh" && ! -L "$repo_dir/config/zsh/env.zsh" ]] ||
    fail 'setup corrupted tracked config/zsh/env.zsh via symlinked parent dir'
printf 'setup.sh backs up existing files, tightens .secrets, guards same-file, and is idempotent\n'
