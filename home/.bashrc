# If not running interactively, don't do anything
[ -z "$PS1" ] && return

shopt -s histappend

HISTSIZE=-1
HISTFILESIZE=-1
HISTCONTROL=ignorespace:ignoredups:erasedups

# check the window size after each command and, if necessary,
# update the values of LINES and COLUMNS.
shopt -s checkwinsize

# make less more friendly for non-text input files, see lesspipe(1)
[ -x /usr/bin/lesspipe ] && eval "$(SHELL=/bin/sh lesspipe)"

# Let less-based pagers use the wheel, and exit if output fits on one screen.
export LESS='--mouse -F'

function prompt_command() {
    local -r pipe_status=("${PIPESTATUS[@]}")   # Capture before it's overwritten
    PS1=""                                      # Reset the prompt

    # Add a status line whenever something "interesting" happens
    if [[ -n $cmd_start_time ]]; then       # Only display once
        # Show pipeline status on failure (Bold, Bright Red).
        local failed status status_str
        for status in "${pipe_status[@]}"; do
            [[ -n $status_str ]] && status_str+=" | "
            status_str+=$status
            [[ $status -ne 0 ]] && failed=1
        done
        [[ -n $failed ]] && PS1+="\[\e[1;91m\]$status_str\[\e[m\]"

        # Show the execution time for commands that took a while
        local duration=$((SECONDS - cmd_start_time))
        if [[ $duration -ge 5 ]]; then
            local str="$((duration%60 ))s" &&
                ((duration/=60)) && str="$((duration%60))m $str" &&
                ((duration/=60)) && str="$((duration%24))h $str" &&
                ((duration/=24)) && str="$((duration   ))d $str"

            [[ -n $PS1 ]] && PS1+="\011"    # Add padding when needed
            PS1+="\[\e[2;37m\]$str\[\e[m\]" # (Dim, Gray)
        fi

        # If we have something to report, then the main prompt should
        # follow on a new line
        [[ -n $PS1 ]] && PS1+="\n"

        # Indicate we've already evaluated the previous command's status
        cmd_start_time=
    fi

    # Set the title if this is an xterm
    [[ $TERM == xterm* ]] || [[ $TERM == rxvt* ]] &&
        PS1+="\[\e]0;\u@\h: \w\a\]"             # user@host: path

    # Build an execution-context suffix for the host.
    local prompt_context
    if [[ ${BASH_PROMPT_SHOW_SSH:-1} != 0 ]] &&
            [[ -n $SSH_CLIENT || -n $SSH_CONNECTION ]]; then
        prompt_context=ssh
    fi
    if [[ ${BASH_PROMPT_SHOW_CTR:-1} != 0 ]] &&
            [[ -f /.dockerenv || -f /run/.containerenv ]]; then
        [[ -n $prompt_context ]] && prompt_context+="/"
        prompt_context+="ctr"
    fi
    [[ -n $prompt_context ]] && prompt_context="[$prompt_context]"

    # Construct the main prompt
    local user_color='1;92'
    [[ $EUID -eq 0 ]] && user_color='1;91'
    PS1+="\[\e[${user_color}m\]\u\[\e[m\]"      # user (red for root)
    PS1+="\[\e[1;92m\]@\h\[\e[m\]"              # @host (Bold, Bright Green)
    [[ -n $prompt_context ]] &&
        PS1+="\[\e[1;95m\]$prompt_context\[\e[m\]" # context (Bold, Bright Magenta)
    PS1+=":"                                    # :
    PS1+="\[\e[1;94m\]\w\[\e[m\]"               # path (Bold, Bright Blue)

    # Determine if the prompt is too long
    local mock_prompt="\u@\h${prompt_context}:\w\\$ " # Ignore control codes
    mock_prompt=${mock_prompt@P}                # Expand everything
    if [[ $((COLUMNS-${#mock_prompt})) -le 20 ]]; then
        PS1+="\n"
        PS1+="\[\e[${user_color}m\]\u\[\e[m\]"  # user (red for root)
        PS1+="\[\e[1;90m\]@\h\[\e[m\]"          # @host (Bold, Dark Gray)
        [[ -n $prompt_context ]] &&
            PS1+="\[\e[1;95m\]$prompt_context\[\e[m\]" # context (Bold, Bright Magenta)
    fi

    # Finish the prompt
    PS1+="\\$ "                                 # $ for user, # for root

    # Emphasize whatever the user types.  $PS0 will reset everything.
    PS1+="\[\e[1m\]"                            # (Bold)
}
PROMPT_COMMAND="prompt_command"

# Reset all text properties before command is run
PS0+="\[\e[m\]"

function is_prompt_component() {
    local prompt_component

    if [[ "$(declare -p PROMPT_COMMAND 2>/dev/null)" == "declare -a"* ]]; then
        for prompt_component in "${PROMPT_COMMAND[@]}"; do
            [[ "$prompt_component" == "$BASH_COMMAND" ]] && return 0
        done
        return 1
    fi

    [[ "$PROMPT_COMMAND" == *"$BASH_COMMAND"* ]]
}

function pre_command() {
    # The debug trap is called for a number of reasons, most of which we
    # don't care about.  The following tries to filter out any commands
    # that weren't entered at the prompt.  Complex expressions might
    # slip by, but whatever.  This covers 99% of all use cases.
    [[ -n "$COMP_LINE" ]] && return                         # Bash completion
    is_prompt_component && return                           # Prompt components
    [[ "$BASH_COMMAND" == "__fzf_history__" ]] && return    # fzf key bindings

    # Note that using $EDITOR to create commands causes some weird
    # behavior.  The following filters out implicit background commands,
    # which fixes some of the problems with setting the cmd start time.
    # Nonetheless, you'll still see behavior like the following:
    #
    #   user@host:~$ ...        <-- Some command created by $EDITOR.
    #   cd my/path/             <-- Command echo of what was returned by
    #                               $EDITOR (as expected).
    #   pre_command             <-- The name of this function.  Not sure
    #                               why this is printed; perhaps command
    #                               echo is still on.
    #   user@host:~$            <-- The command completes; a new prompt
    #                               is printed.  Note the directory did
    #                               NOT update.
    #                           <-- Wait for a bit, then hit enter to
    #                               draw a new prompt.
    #   10s                     <-- The new prompt prints the time since
    #                               `cd my/path/` was started.
    #   user@host:~/my/path$    <-- The directory is printed, everything
    #                               returns to normal.
    [[ "$BASH_COMMAND" == 'fc -e "${VISUAL:-${EDITOR:-vi}}"' ]] && return
    [[ "$BASH_COMMAND" == "${VISUAL:-${EDITOR:-vi}} /tmp/bash-"* ]] && return

    # Set a command's start time only once.  If it was set on each
    # function invocation, chained commands would keep resetting the
    # timer.  It'll get cleared out later when the prompt is redrawn.
    cmd_start_time=${cmd_start_time:-$SECONDS}
}
trap pre_command debug

function cleanup() {
    # Fidget with the history so that duplicates are properly removed
    history -n  # Read lines not already read from ~/.bash_history
    history -w  # Overwrite ~/.bash_history with current history list
    history -c  # Clear history list
    history -r  # Append contents of ~/.bash_history to history list
}
trap cleanup exit

# Helper functions
function source_file { [[ -f $1 ]] || return 0; source "$1"; }  # Source file if present
function source_var { [[ -n $1 ]] && source $1; }   # Source var if set

# Mark the pane before Codex starts so tmux can display Codex's native terminal
# title. The marker is set by this normal-user shell; isolated Codex processes
# still receive neither TMUX nor the tmux socket.
function codex() {
    local codex_pane_marked=0
    local codex_status

    if [[ -n ${TMUX:-} && -n ${TMUX_PANE:-} ]] &&
            command tmux set-option -p -t "$TMUX_PANE" \
                @codex-title-active 1 2>/dev/null; then
        codex_pane_marked=1
    fi

    command codex "$@"
    codex_status=$?

    if [[ $codex_pane_marked -eq 1 ]]; then
        command tmux set-option -p -u -t "$TMUX_PANE" \
            @codex-title-active 2>/dev/null || true
    fi
    return "$codex_status"
}

# Enable fzf magic.  Note that even though 'vi' mode was already enabled
# in ~/.inputrc, it must be set again for fzf to properly detect it.
set -o vi
source_file "/usr/share/fzf/key-bindings.bash"
source_file "/usr/share/doc/fzf/examples/key-bindings.bash"
source_file "/usr/share/fzf/completion.bash"
source_file "/usr/share/doc/fzf/examples/completion.bash"

# Enable zoxide, if installed
if [[ $(type -P zoxide) ]]; then
    eval "$(zoxide init bash)"
fi

# Helper Functions
function dotfile_import() { (
    set -e
    local -r dot_dir="${HOME}/Projects/dotfiles/home"   # Assume installation path

    local -r src_file="$(readlink -f $1)"
    local -r src_dir="$(dirname "$src_file")/"

    [[ $src_dir == $HOME* ]]    || { echo "Error: The file isn't in '$HOME'"; exit 1; }
    [[ -d $dot_dir ]]           || { echo "Error: The directory '$dot_dir' does not exist"; exit 1; }

    local -r root_file="${src_file#$HOME}"

    local -r dst_file="${dot_dir}${root_file}"
    local -r dst_dir="$(dirname "$dst_file")/"

    echo "Moving ~$root_file"
    echo

    set -x
    mkdir -p "$dst_dir"
    mv "$src_file" "$dst_dir"
    ln -rs "$dst_file" "$src_dir"
)
}

function tmuxp_session() {
    [[ $(type -P tmuxp) ]] || { echo "Error: tmuxp is not installed"; return 1; }
    [[ $(type -P fzf) ]] || { echo "Error: fzf is not installed"; return 1; }
    [[ $(type -P jq) ]] || { echo "Error: jq is not installed"; return 1; }

    local session_name
    session_name=$(
        tmuxp ls --json |
            jq -r '.workspaces[].name' |
            fzf --prompt='tmuxp session> ' \
                --height=40% \
                --reverse
    ) || return 1

    [[ -n $session_name ]] || return 1
    tmuxp load "$session_name"
}
alias ts='tmuxp_session'

function tmux_session() {
    [[ $(type -P tmux) ]] || { echo "Error: tmux is not installed"; return 1; }
    [[ $(type -P fzf) ]] || { echo "Error: fzf is not installed"; return 1; }

    local session_name
    session_name=$(
        tmux list-sessions -F '#{session_name}' 2>/dev/null |
            fzf --prompt='tmux attach> ' \
                --height=40% \
                --reverse
    ) || return 1

    [[ -n $session_name ]] || return 1

    if [[ -n $TMUX ]]; then
        tmux switch-client -t "$session_name"
    else
        tmux attach-session -t "$session_name"
    fi
}
alias ta='tmux_session'

function _terminal_columns() {
    local width

    if [[ ${COLUMNS:-} =~ ^[0-9]+$ && $COLUMNS -gt 0 ]]; then
        printf '%s\n' "$COLUMNS"
        return
    fi

    width=$(tput cols 2>/dev/null) &&
        [[ $width =~ ^[0-9]+$ && $width -gt 0 ]] ||
        width=80
    printf '%s\n' "$width"
}

function glow() {
    command glow --width "$(_terminal_columns)" "$@"
}

function askman() {
    command "$HOME/.local/bin/askman" "$@"
}

# Colorize popular commands
GRC_ALIASES=true
if [[ -f /etc/profile.d/grc.sh ]]; then
    source /etc/profile.d/grc.sh
    unalias diff 2>/dev/null || true
    unalias gcc 2>/dev/null || true
    unalias g++ 2>/dev/null || true
    unalias make 2>/dev/null || true
fi

alias diff='diff --color=auto'
alias grep='grep --color=auto --exclude-dir={.svn,__pycache__}'

[[ $(type -P bat) ]] && bat=bat
[[ $(type -P batcat) ]] && bat=batcat
if [[ -n $bat ]]; then
    alias cat='$bat'
    alias view="$bat --paging=always --pager 'less -RF' --style=plain"
    alias fview="fzf --preview '$bat --color \"always\" {}'"
else
    alias view='less'
    alias fview="fzf --preview 'cat {}'"
fi

if [[ $(type -P eza) ]]; then
    # For performance reasons, eza doesn't list a file's git status by
    # default.  Enable it anyway.  This is only a issue with large
    # repos/directories; we can fall back to ls if needed.
    alias ls='eza'
    alias ll='eza -la --git'
    alias lt='eza -I "__pycache__" --git --tree'
    alias llt='eza -laI ".cache|.git|.hg|.svn|.clangd|__pycache__" --git --tree'
else
    alias ls='ls --color=auto'
    alias ll='ls -lah'
    alias lt='tree -CI "__pycache__"'
    alias llt='tree -CaI ".cache|.git|.hg|.svn|.clangd|__pycache__"'
fi

# Git helper funcs
function _git_pick_changed() {
    local tracked_only="$1"
    local preview_file_cmd

    if [[ -n $bat ]]; then
        preview_file_cmd="\"$bat\" --color=always -- {}"
    else
        preview_file_cmd='cat -- {}'
    fi

    git rev-parse --is-inside-work-tree >/dev/null 2>&1 ||
        { echo "Error: Not in a git repository"; return 1; }

    {
        git diff --name-only
        git diff --cached --name-only
        [[ $tracked_only == tracked ]] || git ls-files --others --exclude-standard
    } |
        sort -u |
        fzf --multi \
            --prompt='git files> ' \
            --preview="
                if git ls-files --error-unmatch -- {} >/dev/null 2>&1; then
                    git diff --color=always HEAD -- {} 2>/dev/null ||
                        git diff --cached --color=always -- {} 2>/dev/null
                else
                    $preview_file_cmd
                fi
            "
}

function ga() {
    local files=()

    mapfile -t files < <(_git_pick_changed) || return
    [[ ${#files[@]} -gt 0 ]] || return
    git add -- "${files[@]}"
}

function gd() {
    local files=()
    local diff_status

    mapfile -t files < <(_git_pick_changed tracked) || return
    [[ ${#files[@]} -gt 0 ]] || return

    if git rev-parse --verify HEAD >/dev/null 2>&1; then
        git diff HEAD -- "${files[@]}"
    else
        git diff -- "${files[@]}"
        diff_status=$?
        [[ $diff_status -le 1 ]] || return "$diff_status"

        git diff --cached -- "${files[@]}"
        diff_status=$?
        [[ $diff_status -le 1 ]] || return "$diff_status"
    fi
}

alias gs='git status'
alias gl='git lg'

# Prefer Neovim when available; otherwise let `nvim` fall back to Vim.
if [[ $(type -P nvim) ]]; then
    alias vim='nvim'
else
    alias nvim='vim'
fi

# Misc aliases
alias sudo='sudo '
alias hist='history | sort -uk 2 | sort -n | grep'
alias fman='compgen -c | fzf | xargs man'

# Source machine-local bash customizations after shared defaults.
source_file "$HOME/.bashrc.local"
