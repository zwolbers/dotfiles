#!/usr/bin/env bash

set -euo pipefail

PROJECTS_DIR="${HOME}/Projects"
DOTFILES_DIR="${PROJECTS_DIR}/dotfiles"
HTTPS_URL="https://github.com/zwolbers/dotfiles.git"
SSH_URL="git@github.com:zwolbers/dotfiles.git"

say() {
    printf '%s\n' "$*"
}

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

require_commands() {
    local missing=()
    local command_name

    for command_name in "$@"; do
        if ! command -v "$command_name" >/dev/null 2>&1; then
            missing+=("$command_name")
        fi
    done

    if [ "${#missing[@]}" -gt 0 ]; then
        die "missing required commands: ${missing[*]}"
    fi
}

ensure_checkout() {
    mkdir -p "$PROJECTS_DIR"

    if [ -e "$DOTFILES_DIR" ]; then
        if git -C "$DOTFILES_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
            say "Using existing checkout at $DOTFILES_DIR"
            return 0
        fi

        die "$DOTFILES_DIR already exists and is not a git checkout"
    fi

    say "Cloning $HTTPS_URL into $DOTFILES_DIR"
    git clone "$HTTPS_URL" "$DOTFILES_DIR"
}

set_origin_to_ssh() {
    git -C "$DOTFILES_DIR" remote set-url origin "$SSH_URL"
    git -C "$DOTFILES_DIR" remote set-url --push origin "$SSH_URL"
    say "Updated origin to SSH."
}

maybe_switch_origin_to_ssh() {
    local current_url
    local reply
    local remote_mode

    if ! current_url="$(git -C "$DOTFILES_DIR" remote get-url origin 2>/dev/null)"; then
        say "Skipping SSH prompt because no origin remote was found."
        return 0
    fi

    case "$current_url" in
        "$SSH_URL")
            say "origin already uses SSH."
            return 0
            ;;
        "$HTTPS_URL")
            ;;
        *)
            say "Leaving origin unchanged because it does not match the expected GitHub HTTPS URL: $current_url"
            return 0
            ;;
    esac

    remote_mode="${DOTFILES_REMOTE:-prompt}"
    case "$remote_mode" in
        ssh)
            set_origin_to_ssh
            return 0
            ;;
        https)
            say "Keeping origin on HTTPS because DOTFILES_REMOTE=https."
            return 0
            ;;
        prompt)
            ;;
        *)
            die "DOTFILES_REMOTE must be one of: prompt, ssh, https"
            ;;
    esac

    if ! ( : <> /dev/tty ) 2>/dev/null; then
        say "Skipping SSH prompt because no interactive TTY is available."
        return 0
    fi

    exec 3<> /dev/tty

    printf 'Switch the dotfiles origin remote to SSH (%s)? [y/N] ' "$SSH_URL" >&3
    if ! read -r reply <&3; then
        say "Left origin on HTTPS."
        exec 3>&-
        exec 3<&-
        return 0
    fi

    exec 3>&-
    exec 3<&-

    case "$reply" in
        [yY]|[yY][eE][sS])
            git -C "$DOTFILES_DIR" remote set-url origin "$SSH_URL"
            git -C "$DOTFILES_DIR" remote set-url --push origin "$SSH_URL"
            say "Updated origin to SSH."
            ;;
        *)
            say "Left origin on HTTPS."
            ;;
    esac
}

main() {
    require_commands git make stow curl nvim tmux
    ensure_checkout

    cd "$DOTFILES_DIR"
    make home nvim tmux

    maybe_switch_origin_to_ssh
}

main "$@"
