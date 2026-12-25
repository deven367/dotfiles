#!/bin/bash
# Bootstrap for deven367/dotfiles, `luddy` branch (IU Luddy GPU servers
# al/bl/cl/dl; /u/demistry is a shared 10 GB NFS home). Safe to re-run
# (idempotent). Optional steps prompt only on a TTY; non-interactive runs
# (e.g. `ssh al bash ~/dotfiles/setup.sh`) do just the core linking.

say()  { printf '\n== %s ==\n' "$*"; }
ask()  { local a; [ -t 0 ] || return 1; printf '%s [y/N]: ' "$1"; read -r a; [[ $a == [yY]* ]]; }
link() { mkdir -p "$(dirname "$2")"; ln -sfn "$1" "$2"; echo "  linked $2 -> $1"; }

say "Linking shell configs"
link "$HOME/dotfiles/.bash_aliases" "$HOME/.bash_aliases"
link "$HOME/dotfiles/bin" "$HOME/bin"
link "$HOME/dotfiles/.zshenv" "$HOME/.zshenv"
link "$HOME/dotfiles/.zprofile" "$HOME/.zprofile"
link "$HOME/dotfiles/.env.sh" "$HOME/.env.sh"
link "$HOME/dotfiles/config/zsh/env.zsh" "$HOME/.config/zsh/env.zsh"

say "Secrets"
if [ -f "$HOME/.secrets" ]; then
    chmod 600 "$HOME/.secrets"
    echo "  ~/.secrets exists (kept, chmod 600)"
else
    (umask 077 && cp "$HOME/dotfiles/.secrets.example" "$HOME/.secrets")
    echo "  created ~/.secrets from template — FILL IN THE KEYS"
fi

say "Interactive bash (~/.bashrc)"
# zsh is the login shell; this keeps interactive bash on the same env.
# env.zsh also sources ~/.secrets. Appended once, guarded by a marker.
if grep -q '>>> dotfiles (luddy) >>>' "$HOME/.bashrc" 2>/dev/null; then
    echo "  ~/.bashrc already configured"
else
    cat >> "$HOME/.bashrc" <<'RC'

# >>> dotfiles (luddy) >>>
export BASH_ENV="$HOME/.env.sh"
[ -f "$HOME/.config/zsh/env.zsh" ] && . "$HOME/.config/zsh/env.zsh"
[ -f "$HOME/.bash_aliases" ] && . "$HOME/.bash_aliases"
# <<< dotfiles (luddy) <<<
RC
    echo "  appended dotfiles block to ~/.bashrc"
fi

say "Login bash (~/.bash_profile)"
# ~/.bashrc returns early when non-interactive, so `bash -l -c ...` needs
# the shared env from here too.
if grep -q '>>> dotfiles (luddy) >>>' "$HOME/.bash_profile" 2>/dev/null; then
    echo "  ~/.bash_profile already configured"
else
    cat >> "$HOME/.bash_profile" <<'RC'

# >>> dotfiles (luddy) >>>
export BASH_ENV="$HOME/.env.sh"
[ -f "$HOME/.env.sh" ] && . "$HOME/.env.sh"
# <<< dotfiles (luddy) <<<
RC
    echo "  appended dotfiles block to ~/.bash_profile"
fi

if ask "install/configure vim (amix/vimrc)?"; then
    say "vim"
    if [ ! -d "$HOME/.vim_runtime" ]; then
        git clone --depth=1 https://github.com/amix/vimrc.git "$HOME/.vim_runtime"
    fi
    sh "$HOME/.vim_runtime/install_awesome_vimrc.sh"
fi

if ask "install/configure tmux (gpakosz/.tmux)?"; then
    say "tmux"
    if [ ! -d "$HOME/.tmux" ]; then
        git clone https://github.com/gpakosz/.tmux.git "$HOME/.tmux"
    fi
    ln -sfn "$HOME/.tmux/.tmux.conf" "$HOME/.tmux.conf"
fi

if [ "${SHELL##*/}" = zsh ] && ask "install/configure oh-my-zsh?"; then
    say "oh-my-zsh"
    if [ ! -d "$HOME/.oh-my-zsh" ]; then
        sh -c "$(curl -fsSL https://raw.github.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
    fi
fi

say "Done. Open a new shell."
