[[ $(type -P nvim) ]] && export EDITOR="nvim" || export EDITOR="vim"
export DIFFPROG="nvim -d"
export BAT_THEME="TwoDark"
export BAT_STYLE="changes,header,numbers"
export BAT_PAGER=""

export PATH="$HOME/bin:$PATH:$HOME/.cabal/bin:$HOME/.local/bin"

# Add RubyGems to PATH, if installed
ruby_path=$([ -d ~/.gem ] && find $HOME/.gem -name bin -not -path '*gems*' -type d | sort | tail -n 1 2>/dev/null)
if [[ ! -z $ruby_path ]]; then
    export PATH="$PATH:$ruby_path"
fi

if [[ $- == *i* ]] && [[ -z $DISPLAY ]] && [[ ${XDG_VTNR:-0} -eq 1 ]] && [[ -x "$(command -v startx)" ]]; then
    exec ssh-agent startx
fi
