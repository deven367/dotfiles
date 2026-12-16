[ -r /etc/bashrc ] && . /etc/bashrc

if [ -n "${BASH_ENV:-}" ] && [ "$BASH_ENV" != "$HOME/.env.sh" ] && [ ! "$BASH_ENV" -ef "$HOME/.env.sh" ]; then
    export SITE_BASH_ENV="$BASH_ENV"
fi
export BASH_ENV="$HOME/.env.sh"
[ -r "$BASH_ENV" ] && . "$BASH_ENV"

case $- in
    *i*) ;;
    *) return ;;
esac

# Some login shells reach this file through both /etc/profile and .bash_profile,
# while still allowing manual `source ~/.bashrc` reloads.
if [ -n "${__FROM_BASH_PROFILE:-}" ] && [ -n "${__RC_DONE:-}" ]; then
    return
fi
__RC_DONE=1

HISTCONTROL=ignoreboth
HISTSIZE=10000
HISTFILESIZE=20000
shopt -s histappend checkwinsize

PS1='\[\e[32m\]\u@\h\[\e[0m\]:\[\e[34m\]\w\[\e[0m\]\$ '
if command -v dircolors >/dev/null 2>&1; then
    eval "$(dircolors -b)"
    alias ls='ls --color=auto'
    alias grep='grep --color=auto'
fi
[ -r "$HOME/.bash_aliases" ] && . "$HOME/.bash_aliases"

if [ -r /usr/share/bash-completion/bash_completion ]; then
    . /usr/share/bash-completion/bash_completion
elif [ -r /etc/bash_completion ]; then
    . /etc/bash_completion
fi

command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init bash)"
[ -t 0 ] && [ -r "$HOME/.fzf.bash" ] && . "$HOME/.fzf.bash"

# Use with-secrets for individual commands. Slurm's default --export=ALL
# passes the interactive shell's exported variables to jobs.
if [ -r "$HOME/.bashrc.local" ]; then
    . "$HOME/.bashrc.local"
fi
