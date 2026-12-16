if [ -r "$HOME/.bashrc" ]; then
    __FROM_BASH_PROFILE=1
    . "$HOME/.bashrc"
    unset __FROM_BASH_PROFILE
fi
