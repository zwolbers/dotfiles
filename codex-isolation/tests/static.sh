#!/usr/bin/bash

set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
isolation_dir=$(realpath -e -- "$script_dir/..")
repo_dir=$(realpath -e -- "$isolation_dir/..")

temporary_dir=$(mktemp -d)
trap 'rm -rf -- "$temporary_dir"' EXIT

bash_sources=(
    "$isolation_dir/install.sh"
    "$isolation_dir/bin/codex-isolationctl"
    "$isolation_dir/bin/codex-launch"
    "$isolation_dir/bin/codex-share-project"
    "$isolation_dir/libexec/codex-isolation-launch"
    "$isolation_dir/libexec/codex-isolation-probe"
    "$isolation_dir/libexec/codex-isolation-real"
)

bash -n "${bash_sources[@]}"
printf 'ok   Bash syntax\n'

python3 -c 'import sys, tomllib; tomllib.load(open(sys.argv[1], "rb"))' \
    "$repo_dir/codex/.codex/config.toml"
python3 -c 'import sys, tomllib; data = tomllib.load(open(sys.argv[1], "rb")); assert data["check_for_update_on_startup"] is False' \
    "$isolation_dir/requirements.toml"
rg -Fq 'terminal_title = ["activity", "thread-title"]' \
    "$repo_dir/codex/.codex/config.toml"
if rg -n 'tui\.terminal_title=\[\]|CODEX_TMUX_STATUS' \
    "$isolation_dir/bin" "$isolation_dir/libexec" "$repo_dir/home/.bashrc"; then
    printf 'FAIL custom Codex title override remains\n' >&2
    exit 1
fi
rg -Fq '@codex-title-active' "$isolation_dir/bin/codex-launch"
rg -Fq '@codex-title-active' "$repo_dir/home/.bashrc"
rg -Fq '#{@codex-title-active}' "$repo_dir/home/.config/tmux/tmux.conf"
rg -Fq 'SYSTEMD_ADJUST_TERMINAL_TITLE=0' \
    "$isolation_dir/libexec/codex-isolation-launch"
printf 'ok   native Codex title configuration\n'

rg -Fq 'app-server-control/app-server-control.sock' \
    "$isolation_dir/libexec/codex-isolation-launch"
rg -Fq 'set -- --remote unix:// -C "$cwd" "$@"' \
    "$isolation_dir/libexec/codex-isolation-launch"
rg -Fq 'if [[ $profile == normal && -S $normal_app_server_socket ]]' \
    "$isolation_dir/libexec/codex-isolation-launch"

routing_function=$(sed -n \
    '/^normal_command_uses_app_server() {$/,/^}$/p' \
    "$isolation_dir/libexec/codex-isolation-launch")
eval "$routing_function"
cwd_function=$(sed -n \
    '/^command_has_explicit_cwd() {$/,/^}$/p' \
    "$isolation_dir/libexec/codex-isolation-launch")
eval "$cwd_function"
normal_command_uses_app_server
normal_command_uses_app_server 'start a session'
normal_command_uses_app_server --config model='"gpt-5.6"' resume thread-id
normal_command_uses_app_server queue --thread thread-id --message hello
! normal_command_uses_app_server exec --json 'echo hello'
! normal_command_uses_app_server resume thread-id --remote ws://example.invalid
! normal_command_uses_app_server --version
command_has_explicit_cwd -C /home/codex/Projects/example resume thread-id
command_has_explicit_cwd -C/home/codex/Projects/example resume thread-id
command_has_explicit_cwd --cd /home/codex/Projects/example resume thread-id
command_has_explicit_cwd --cd=/home/codex/Projects/example resume thread-id
! command_has_explicit_cwd --config model='"gpt-5.6"' resume thread-id
printf 'ok   normal sessions prefer the Remote app server\n'

if command -v tmux >/dev/null; then
    tmux_socket=codex-isolation-test-$$
    if TMUX_TMPDIR="$temporary_dir" tmux -L "$tmux_socket" -f /dev/null \
            new-session -d -s title-test -n shell 'sleep 5' &&
            pane=$(TMUX_TMPDIR="$temporary_dir" tmux -L "$tmux_socket" \
                display-message -p -t title-test:0 '#{pane_id}' 2>/dev/null); then
        window_name=$(TMUX_TMPDIR="$temporary_dir" tmux -L "$tmux_socket" \
            display-message -p -t "$pane" '#{window_name}')
        TMUX_TMPDIR="$temporary_dir" tmux -L "$tmux_socket" \
            select-pane -t "$pane" -T 'Native Codex title'
        TMUX_TMPDIR="$temporary_dir" tmux -L "$tmux_socket" \
            set-option -p -t "$pane" @codex-title-active 1
        test "$(TMUX_TMPDIR="$temporary_dir" tmux -L "$tmux_socket" \
            display-message -p -t "$pane" \
            '#{?#{==:#{@codex-title-active},1},#{pane_title},#{window_name}}')" = \
            'Native Codex title'
        TMUX_TMPDIR="$temporary_dir" tmux -L "$tmux_socket" \
            set-option -p -u -t "$pane" @codex-title-active
        test "$(TMUX_TMPDIR="$temporary_dir" tmux -L "$tmux_socket" \
            display-message -p -t "$pane" \
            '#{?#{==:#{@codex-title-active},1},#{pane_title},#{window_name}}')" = \
            "$window_name"
        TMUX_TMPDIR="$temporary_dir" tmux -L "$tmux_socket" kill-server
        printf 'ok   tmux pane title marker\n'
    else
        printf 'skip tmux socket access is blocked by the current sandbox\n'
    fi
else
    printf 'skip tmux pane title marker test: tmux is not installed\n'
fi

test "$(git config --file "$repo_dir/home/.config/git/config" --get user.name)" = \
    'Zach Wolbers'
test "$(git config --file "$repo_dir/home/.config/git/config" --get include.path)" = \
    config.local
rg -Fq 'git config --global --includes --get "$key"' \
    "$isolation_dir/install.sh"
printf 'ok   TOML and Git config syntax\n'

rg -Fq 'systemctl stop "$remote_unit"' \
    "$isolation_dir/libexec/codex-isolation-launch"
rg -Fq 'run_transient_and_return normal "$CODEX_PROJECTS"' \
    "$isolation_dir/libexec/codex-isolation-launch"
rg -Fq 'systemctl start "$remote_unit"' \
    "$isolation_dir/libexec/codex-isolation-launch"
printf 'ok   centrally managed Codex updates\n'

sed -e 's#^ExecStart=.*#ExecStart=/usr/bin/true#' \
    -e 's#^User=.*#User=65534#' \
    -e 's#^Group=.*#Group=65534#' \
    -e '/^SupplementaryGroups=/d' \
    "$isolation_dir/systemd/codex-remote.service" \
    >"$temporary_dir/codex-remote.service"
if systemd_output=$(systemd-analyze verify \
    "$temporary_dir/codex-remote.service" 2>&1); then
    printf 'ok   systemd unit syntax\n'
elif grep -Fq 'Failed to enable SO_PASSCRED' <<<"$systemd_output"; then
    # The current Codex sandbox denies the socket option used by systemd's
    # offline verifier. A normal host shell still performs the full check.
    printf 'skip systemd verifier is blocked by the current outer sandbox\n'
else
    printf '%s\n' "$systemd_output" >&2
    printf 'FAIL systemd unit syntax\n' >&2
    exit 1
fi

if rg -n '/home/zwolbers|\bzwolbers\b' \
    "$isolation_dir/bin" "$isolation_dir/libexec" \
    "$isolation_dir/install.sh" \
    "$isolation_dir/systemd" "$isolation_dir/sysusers" \
    "$isolation_dir/tmpfiles"; then
    printf 'FAIL normal username is hard-coded in installed logic\n' >&2
    exit 1
fi
printf 'ok   normal username remains detected/configured\n'

rg -q -- '--property=ProtectHome=tmpfs' \
    "$isolation_dir/libexec/codex-isolation-launch"
rg -Fq 'readonly app_server_socket_dir="/tmp/codex-daemon-$(id -u "$CODEX_USER")"' \
    "$isolation_dir/libexec/codex-isolation-launch"
rg -Fq -- '--property="BindPaths=$app_server_socket_dir"' \
    "$isolation_dir/libexec/codex-isolation-launch"
rg -Fq "printf '[Service]\\nBindPaths=%s\\n'" "$isolation_dir/install.sh"
rg -Fq "printf 'd %s 0700 %s %s -\\n'" "$isolation_dir/install.sh"
rg -q '^ProtectHome=tmpfs$' "$isolation_dir/systemd/codex-remote.service"
rg -Fq -- '--property=NoNewPrivileges=yes' \
    "$isolation_dir/libexec/codex-isolation-launch"
rg -q '^NoNewPrivileges=yes$' "$isolation_dir/systemd/codex-remote.service"
if rg -n -- '--property=RestrictSUIDSGID=(yes|true|1)|^RestrictSUIDSGID=(yes|true|1)$' \
        "$isolation_dir/libexec/codex-isolation-launch" \
        "$isolation_dir/systemd/codex-remote.service"; then
    printf 'FAIL RestrictSUIDSGID blocks the nested bubblewrap sandbox\n' >&2
    exit 1
fi
rg -q 'IPAddressDeny=100\.64\.0\.0/10' \
    "$isolation_dir/libexec/codex-isolation-launch" \
    "$isolation_dir/systemd/codex-remote.service"
rg -q 'InaccessiblePaths=-/run/tailscale' \
    "$isolation_dir/libexec/codex-isolation-launch" \
    "$isolation_dir/systemd/codex-remote.service"
rg -Fq 'dotfiles_codex_home=/home/codex/.codex-dotfiles' \
    "$isolation_dir/libexec/codex-isolation-launch"
rg -Fq 'InaccessiblePaths=-/home/codex/.codex-dotfiles' \
    "$isolation_dir/systemd/codex-remote.service"
rg -Fq 'check_inaccessible_tree' \
    "$isolation_dir/libexec/codex-isolation-probe"
rg -Fq 'd /home/codex/.codex-dotfiles 2770 codex codex-work -' \
    "$isolation_dir/tmpfiles/codex-isolation.tmpfiles"
if rg -n -- '--setenv=TMUX|Environment=TMUX' \
    "$isolation_dir/libexec" "$isolation_dir/systemd"; then
    printf 'FAIL tmux server environment is forwarded\n' >&2
    exit 1
fi
printf 'ok   outer sandbox invariants\n'

rg -q '/usr/lib/codex-isolation/codex-isolation-real' \
    "$isolation_dir/systemd/codex-remote.service" \
    "$isolation_dir/libexec/codex-isolation-launch" \
    "$isolation_dir/libexec/codex-isolation-probe"
if rg -n '/usr/local/libexec/codex-isolation' \
    "$isolation_dir/bin" "$isolation_dir/libexec" "$isolation_dir/systemd"; then
    printf 'FAIL packaged launchers still reference legacy libexec paths\n' >&2
    exit 1
fi
printf 'ok   packaged paths\n'

if [[ $(id -un) == codex ]]; then
    # The nested Codex user namespace intentionally hides the normal account's
    # numeric ownership, so the configurator's ownership validation cannot be
    # exercised from an isolated session.
    printf 'skip configurator dry run inside the isolated account\n'
else
    "$isolation_dir/install.sh" --dry-run \
        --normal-user "$(id -un)" --dotfiles "$repo_dir" >/dev/null
    printf 'ok   configurator dry run\n'
fi

makepkg --dir "$isolation_dir" --printsrcinfo >/dev/null
mkdir -p "$temporary_dir/sources"
SRCDEST="$temporary_dir/sources" \
    makepkg --dir "$isolation_dir" --verifysource >/dev/null
if rg -n "'SKIP'|\"SKIP\"" "$isolation_dir/PKGBUILD"; then
    printf 'FAIL PKGBUILD contains unchecked sources\n' >&2
    exit 1
fi
printf 'ok   PKGBUILD metadata\n'

if command -v shellcheck >/dev/null; then
    shellcheck "${bash_sources[@]}"
    printf 'ok   ShellCheck\n'
else
    printf 'skip ShellCheck is not installed\n'
fi

printf 'all static checks passed\n'
