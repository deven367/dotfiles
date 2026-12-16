# Compatibility for callers that source the previous environment path.
[ -r "$HOME/.env.sh" ] && . "$HOME/.env.sh"
