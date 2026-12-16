# /etc/zprofile sources /etc/profile after ~/.zshenv, which can reset BASH_ENV.
if [ -n "${BASH_ENV:-}" ] && [ "$BASH_ENV" != "$HOME/.env.sh" ] && [ ! "$BASH_ENV" -ef "$HOME/.env.sh" ]; then
    export SITE_BASH_ENV="$BASH_ENV"
fi
export BASH_ENV="$HOME/.env.sh"
[ -r "$BASH_ENV" ] && . "$BASH_ENV"
