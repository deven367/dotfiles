#!/bin/bash
set -e

# Link the configs from this checkout. Setup is always non-interactive.
if [ "${1:-}" = "--non-interactive" ]; then
    shift
fi
if [ "$#" -ne 0 ]; then
    printf 'Usage: %s [--non-interactive]\n' "$0" >&2
    exit 2
fi

repo_dir=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

link_file() {
    local source=$1 target=$2 backup suffix=0
    mkdir -p -- "${target%/*}"
    if [ ! -L "$target" ] && [ "$target" -ef "$source" ]; then
        return
    fi
    if [ -L "$target" ] && [ "$(readlink -- "$target")" = "$source" ]; then
        return
    fi
    if [ -e "$target" ] && [ ! -L "$target" ]; then
        backup="$target.pre-dotfiles.bak"
        while [ -e "$backup" ] || [ -L "$backup" ]; do
            suffix=$((suffix + 1))
            backup="$target.pre-dotfiles.bak.$suffix"
        done
        mv -T -- "$target" "$backup"
    fi
    ln -sfnT -- "$source" "$target"
}

for file in .bashrc .bash_profile .env.sh .zshenv .zprofile .bash_aliases bin; do
    link_file "$repo_dir/$file" "$HOME/$file"
done
for file in zsh/env.zsh shell/host.sh; do
    link_file "$repo_dir/config/$file" "$HOME/.config/$file"
done

if [ ! -e "$HOME/.secrets" ] && [ ! -L "$HOME/.secrets" ]; then
    (umask 077; set -C; cat "$repo_dir/.secrets.example" > "$HOME/.secrets")
elif [ -f "$HOME/.secrets" ]; then
    chmod 600 -- "$HOME/.secrets"
fi

mkdir -p -m 700 -- "$HOME/.cache/huggingface"
chmod 700 -- "$HOME/.cache/huggingface"

cluster=${HOME##*/}
scratch=/N/scratch/demistry
case $cluster in
    Quartz|BigRed200)
        if [ -d "$scratch" ] && [ -w "$scratch" ]; then
            mkdir -p -- "$scratch/.cache/"{huggingface,torch} \
                "$scratch/$cluster/cache/"{xdg,uv,pip,triton,torchinductor,cuda}
        fi
        ;;
esac
