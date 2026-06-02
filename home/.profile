if command -v nvim >/dev/null 2>&1; then
    EDITOR=nvim
else
    EDITOR=vim
fi
export EDITOR

export DIFFPROG='nvim -d'
export BAT_THEME='TwoDark'
export BAT_STYLE='changes,header,numbers'
export BAT_PAGER=''

path_prepend() {
    case ":${PATH:-}:" in
        *":$1:"*) ;;
        *) PATH=$1${PATH:+:$PATH} ;;
    esac
}

path_append() {
    case ":${PATH:-}:" in
        *":$1:"*) ;;
        *) PATH=${PATH:+$PATH:}$1 ;;
    esac
}

# Keep PATH updates idempotent so repeated login-shell startup does not duplicate
# entries, such as when tmux creates login shells.
path_prepend "$HOME/bin"
path_append "$HOME/.cabal/bin"
path_append "$HOME/.local/bin"
export PATH

case $- in
    *i*)
        case ${XDG_VTNR:-0} in
            1)
                if [ -z "${DISPLAY:-}" ] && command -v startx >/dev/null 2>&1; then
                    mkdir -p "$HOME/.ssh/agent"
                    exec ssh-agent -a "$HOME/.ssh/agent/desktop" startx
                fi
                ;;
        esac
        ;;
esac
