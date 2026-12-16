# Initialize the environment for Zsh and any child Bash scripts.
if [ -n "${BASH_ENV:-}" ] && [ "$BASH_ENV" != "$HOME/.env.sh" ] && [ ! "$BASH_ENV" -ef "$HOME/.env.sh" ]; then
    export SITE_BASH_ENV="$BASH_ENV"
fi
export BASH_ENV="$HOME/.env.sh"
[ -r "$BASH_ENV" ] && . "$BASH_ENV"
