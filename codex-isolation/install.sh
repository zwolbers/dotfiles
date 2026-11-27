#!/usr/bin/bash

set -euo pipefail

readonly PACKAGE_NAME=codex-isolation
readonly CODEX_USER=codex
readonly WORK_GROUP=codex-work
readonly CODEX_HOME_DIR=/home/codex
readonly CODEX_PROJECTS=/home/codex/Projects
readonly CODEX_DOTFILES_STATE=/home/codex/.codex-dotfiles
readonly INSTALLER_URL=https://chatgpt.com/codex/install.sh
readonly INSTALLED_ASSET_DIR=/usr/share/codex-isolation
readonly INSTALLED_LAUNCHER=/usr/lib/codex-isolation/codex-isolation-launch

normal_user=''
normal_home=''
dotfiles_dir=''
mode=configure
dry_run=0
install_standalone=0
activate=0

usage() {
    cat <<'EOF'
Usage: codex-isolation-configure [OPTIONS]

Provision host-specific state after installing the codex-isolation Arch
package. This command does not own or replace Codex's standalone installation.

Options:
  --dry-run              Print the resolved host plan without changing it.
  --check                Check the packaged installation without changing it.
  --install-standalone   Install/update OpenAI's standalone Codex as `codex`.
  --activate             Make /usr/local/bin/codex select the isolated launcher.
  --normal-user USER     Override normal-user auto-detection.
  --dotfiles DIR         Override the canonical dotfiles repository path.
  -h, --help             Show this help.

The source-tree compatibility name is codex-isolation/install.sh. New machines
should build/install the package first, then run this command with sudo.
EOF
}

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

note() {
    printf '%s\n' "$*"
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run)
            dry_run=1
            ;;
        --check)
            mode=check
            ;;
        --install-standalone)
            install_standalone=1
            ;;
        --activate)
            activate=1
            ;;
        --normal-user)
            [[ $# -ge 2 ]] || die '--normal-user requires an argument'
            normal_user=$2
            shift
            ;;
        --dotfiles)
            [[ $# -ge 2 ]] || die '--dotfiles requires an argument'
            dotfiles_dir=$2
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        --install-deps)
            die 'dependencies now belong to the codex-isolation Arch package'
            ;;
        *)
            die "unknown option: $1"
            ;;
    esac
    shift
done

if [[ $mode == check && ($dry_run -eq 1 || $install_standalone -eq 1 ||
    $activate -eq 1) ]]; then
    die '--check cannot be combined with mutating or dry-run options'
fi

detect_normal_user() {
    local passwd_entry

    if [[ -z $normal_user && -n ${SUDO_USER:-} && ${SUDO_USER:-} != root ]]; then
        normal_user=$SUDO_USER
    fi
    if [[ -z $normal_user && -n $dotfiles_dir ]]; then
        normal_user=$(stat -c %U -- "$dotfiles_dir")
    fi
    [[ -n $normal_user ]] ||
        die 'could not infer the normal user; use --normal-user'
    [[ $normal_user =~ ^[a-z_][a-z0-9_-]*$ ]] ||
        die "invalid normal user name: $normal_user"

    passwd_entry=$(getent passwd "$normal_user" || true)
    normal_home=$(cut -d: -f6 <<<"$passwd_entry")
    [[ -n $normal_home && -d $normal_home ]] ||
        die "normal user has no usable home: $normal_user"
    normal_home=$(realpath -e -- "$normal_home")
    [[ $normal_home == "/home/$normal_user" ]] ||
        die "the current policy expects the normal home at /home/$normal_user"
    [[ $normal_user != "$CODEX_USER" ]] ||
        die 'the normal user and isolated user must be different'

    if [[ -z $dotfiles_dir ]]; then
        dotfiles_dir=$normal_home/Projects/dotfiles
    fi
    dotfiles_dir=$(realpath -e -- "$dotfiles_dir") ||
        die "dotfiles repository does not exist: $dotfiles_dir"
    [[ $dotfiles_dir == "$normal_home/Projects/dotfiles" ]] ||
        die "the current policy expects dotfiles at $normal_home/Projects/dotfiles"
    [[ $(stat -c %U -- "$dotfiles_dir") == "$normal_user" ]] ||
        die "dotfiles repository is not owned by $normal_user"
}

package_is_installed() {
    pacman -Q "$PACKAGE_NAME" >/dev/null 2>&1
}

print_plan() {
    note "normal user:       $normal_user"
    note "normal home:       $normal_home"
    note "dotfiles:          $dotfiles_dir"
    note "isolated user:     $CODEX_USER"
    note "shared projects:   $CODEX_PROJECTS"
    note "package installed: $(package_is_installed && printf yes || printf no)"
    note "install standalone:$([[ $install_standalone -eq 1 ]] && printf ' yes' || printf ' no')"
    note "activate launcher: $([[ $activate -eq 1 ]] && printf yes || printf no)"
    if [[ -x $CODEX_HOME_DIR/.local/bin/codex ]]; then
        note "Codex provider:    standalone ($CODEX_HOME_DIR/.local/bin/codex)"
    elif [[ -x /usr/bin/codex ]]; then
        note 'Codex provider:    transitional Arch package (/usr/bin/codex)'
    elif [[ $install_standalone -eq 1 ]]; then
        note 'Codex provider:    standalone will be installed'
    else
        note 'Codex provider:    MISSING'
    fi
}

user_in_group() {
    id -nG "$1" | tr ' ' '\n' | grep -Fxq "$2"
}

git_config_has_value() {
    local config=$1
    local key=$2
    local expected=$3

    [[ -f $config ]] &&
        git config --file "$config" --get-all "$key" | grep -Fxq "$expected"
}

effective_global_git_value() {
    local owner=$1
    local home=$2
    local key=$3

    run_as_user_from_home "$owner" "$home" env \
        HOME="$home" XDG_CONFIG_HOME="$home/.config" \
        git config --global --includes --get "$key"
}

canonical_dotfiles_git_value() {
    local key=$1

    git config --file "$dotfiles_dir/home/.config/git/config" \
        --includes --get "$key"
}

git_identities_match() {
    local key normal_value codex_value

    for key in user.name user.email; do
        normal_value=$(canonical_dotfiles_git_value "$key") || \
            return 1
        codex_value=$(effective_global_git_value "$CODEX_USER" "$CODEX_HOME_DIR" "$key") || \
            return 1
        [[ -n $normal_value && $codex_value == "$normal_value" ]] || return 1
    done
}

dotfiles_ssh_modes_are_safe() {
    local ssh_dir="$dotfiles_dir/home/.ssh"
    local acl
    local unsafe

    [[ ! -e $ssh_dir ]] && return 0
    [[ -d $ssh_dir && ! -L $ssh_dir ]] || return 1
    unsafe=$(find "$ssh_dir" -xdev -perm /022 -print -quit)
    [[ -z $unsafe ]] || return 1
    acl=$(getfacl -Rcp "$ssh_dir") || return 1
    ! grep -q '^default:' <<<"$acl"
}

check_installation() {
    local failures=0
    local path
    local socket_dir

    check() {
        local description=$1
        shift
        if "$@" >/dev/null 2>&1; then
            printf 'ok   %s\n' "$description"
        else
            printf 'FAIL %s\n' "$description"
            failures=$((failures + 1))
        fi
    }

    check 'codex-isolation package is installed' package_is_installed
    check 'isolated account exists' id "$CODEX_USER"
    socket_dir="/tmp/codex-daemon-$(id -u "$CODEX_USER")"
    check 'app-server socket directory is private and owned by codex' \
        test "$(stat -c '%a:%U' -- "$socket_dir" 2>/dev/null)" = "700:$CODEX_USER"
    check 'Remote Control shares the app-server socket directory' \
        grep -Fqx "BindPaths=$socket_dir" \
        /etc/systemd/system/codex-remote.service.d/socket-directory.conf
    check 'app-server socket directory is recreated at boot' \
        grep -Fqx "d $socket_dir 0700 $CODEX_USER $CODEX_USER -" \
        /etc/tmpfiles.d/codex-isolation-sockets.conf
    check 'shared group exists' getent group "$WORK_GROUP"
    check 'normal user belongs to shared group' user_in_group "$normal_user" "$WORK_GROUP"
    check 'isolated user belongs to shared group' user_in_group "$CODEX_USER" "$WORK_GROUP"
    check 'project root exists' test -d "$CODEX_PROJECTS"
    check 'dotfiles-only Codex state exists' test -d "$CODEX_DOTFILES_STATE"
    check 'root policy exists' test -r /etc/codex/config.toml
    check 'managed update policy exists' test -r /etc/codex/requirements.toml
    check 'automatic Codex updates are disabled' \
        grep -Fqx 'check_for_update_on_startup = false' \
        /etc/codex/requirements.toml
    check 'isolation configuration exists' test -r /etc/codex-isolation.conf
    check 'packaged Remote Control unit exists' \
        test -r /usr/lib/systemd/system/codex-remote.service
    check 'Remote Control marks dotfiles session state inaccessible' \
        grep -Fqx "InaccessiblePaths=-$CODEX_DOTFILES_STATE" \
        /usr/lib/systemd/system/codex-remote.service
    check 'sudo policy validates' visudo -cf /etc/sudoers.d/codex-isolation

    for path in \
        /usr/bin/codex-isolated \
        /usr/bin/codex-dotfiles \
        /usr/bin/codex-isolationctl \
        /usr/bin/codex-share-project \
        /usr/lib/codex-isolation/codex-isolation-launch \
        /usr/lib/codex-isolation/codex-isolation-real \
        /usr/lib/codex-isolation/codex-isolation-probe; do
        check "$path is package-owned" pacman -Qo "$path"
        check "$path is executable" test -x "$path"
    done

    check 'normal Git trusts shared project trees' git_config_has_value \
        "$normal_home/.config/git/config.local" safe.directory "$CODEX_PROJECTS/*"
    check 'isolated Git trusts shared project trees' git_config_has_value \
        "$CODEX_HOME_DIR/.config/git/config.local" safe.directory "$CODEX_PROJECTS/*"
    check 'isolated Git trusts canonical dotfiles' git_config_has_value \
        "$CODEX_HOME_DIR/.config/git/config.local" safe.directory "$dotfiles_dir"
    check 'isolated Git uses the canonical dotfiles commit identity' git_identities_match
    check 'stowed SSH files satisfy OpenSSH permissions' dotfiles_ssh_modes_are_safe
    check 'native Codex terminal titles are configured' \
        grep -Fqx 'terminal_title = ["activity", "thread-title"]' \
        /etc/codex/config.toml
    check 'obsolete Codex title hook is absent' \
        test ! -e "$CODEX_HOME_DIR/.codex/hooks.json"

    if [[ -L /usr/local/bin/codex ]]; then
        check 'activated codex launcher selects packaged launcher' \
            test "$(readlink -f -- /usr/local/bin/codex)" = /usr/bin/codex-isolated
    elif [[ -e /usr/local/bin/codex ]]; then
        printf 'FAIL /usr/local/bin/codex is not the packaged activation symlink\n'
        failures=$((failures + 1))
    else
        note 'ok   isolated codex launcher is not activated'
    fi

    if [[ -x $CODEX_HOME_DIR/.local/bin/codex ]]; then
        note 'ok   OpenAI standalone Codex is installed'
    elif [[ -x /usr/bin/codex ]]; then
        note 'ok   transitional Arch Codex is available'
    else
        note 'FAIL no Codex provider is installed'
        failures=$((failures + 1))
    fi

    if [[ -f $CODEX_HOME_DIR/.codex/auth.json ]]; then
        check 'dotfiles profile has independent authentication state' \
            test -f "$CODEX_DOTFILES_STATE/auth.json"
    fi

    if ((failures > 0)); then
        die "$failures installation check(s) failed"
    fi
}

validate_codex_account() {
    local passwd_entry
    local codex_home_from_passwd
    local codex_group_from_passwd
    local codex_shell_from_passwd
    local codex_uid
    local group

    passwd_entry=$(getent passwd "$CODEX_USER" || true)
    [[ -n $passwd_entry ]] || die 'packaged sysusers rule did not create the codex account'
    codex_home_from_passwd=$(cut -d: -f6 <<<"$passwd_entry")
    codex_shell_from_passwd=$(cut -d: -f7 <<<"$passwd_entry")
    codex_group_from_passwd=$(id -gn "$CODEX_USER")
    codex_uid=$(id -u "$CODEX_USER")

    [[ $codex_home_from_passwd == "$CODEX_HOME_DIR" ]] ||
        die "existing $CODEX_USER account has unexpected home: $codex_home_from_passwd"
    [[ $codex_group_from_passwd == "$CODEX_USER" ]] ||
        die "existing $CODEX_USER account has unexpected primary group: $codex_group_from_passwd"
    [[ $codex_shell_from_passwd == /usr/bin/nologin ]] ||
        die "existing $CODEX_USER account has unexpected shell: $codex_shell_from_passwd"
    [[ $codex_uid -ne 0 && $codex_uid -ne $(id -u "$normal_user") ]] ||
        die "existing $CODEX_USER account has unsafe UID: $codex_uid"

    while IFS= read -r group; do
        [[ $group == "$CODEX_USER" || $group == "$WORK_GROUP" ]] ||
            die "$CODEX_USER has unexpected supplementary group: $group"
    done < <(id -nG "$CODEX_USER" | tr ' ' '\n')
}

require_real_directory_or_absent() {
    local path=$1

    [[ ! -L $path ]] || die "managed Codex directory must not be a symlink: $path"
    [[ ! -e $path || -d $path ]] ||
        die "managed Codex path must be a directory: $path"
}

run_as_user_from_home() {
    local owner=$1
    local home=$2
    shift 2

    runuser -u "$owner" -- /usr/bin/bash -c \
        'cd -- "$1" || exit; shift; exec "$@"' bash "$home" "$@"
}

add_safe_directory() {
    local owner=$1
    local home=$2
    local config=$3
    local directory=$4

    install -d -o "$owner" -g "$(id -gn "$owner")" -m 0755 "$(dirname -- "$config")"
    if [[ ! -e $config ]]; then
        install -o "$owner" -g "$(id -gn "$owner")" -m 0644 /dev/null "$config"
    fi
    if ! run_as_user_from_home "$owner" "$home" env HOME="$home" \
        git config --file "$config" --get-all safe.directory | grep -Fxq "$directory"; then
        run_as_user_from_home "$owner" "$home" env HOME="$home" \
            git config --file "$config" --add safe.directory "$directory"
    fi
}

activate_launcher() {
    local target=/usr/local/bin/codex

    if [[ -L $target ]]; then
        [[ $(readlink -f -- "$target") == /usr/bin/codex-isolated ]] ||
            die "$target is an unrecognized symlink"
        return
    fi
    if [[ -e $target ]]; then
        die "$target exists and is not the codex-isolation activation symlink"
    fi
    ln -s /usr/bin/codex-isolated "$target"
}

install_managed_codex() {
    local temporary_dir=$1

    curl --fail --show-error --silent --location \
        --connect-timeout 15 --max-time 180 \
        "$INSTALLER_URL" --output "$temporary_dir/codex-install.sh"
    chmod 0711 "$temporary_dir"
    chmod 0755 "$temporary_dir/codex-install.sh"
    run_as_user_from_home "$CODEX_USER" "$CODEX_HOME_DIR" env -i \
        HOME="$CODEX_HOME_DIR" \
        USER="$CODEX_USER" \
        LOGNAME="$CODEX_USER" \
        SHELL=/usr/bin/bash \
        PATH="$CODEX_HOME_DIR/.local/bin:/usr/local/bin:/usr/bin" \
        CODEX_HOME="$CODEX_HOME_DIR/.codex" \
        CODEX_INSTALL_DIR="$CODEX_HOME_DIR/.local/bin" \
        CODEX_NON_INTERACTIVE=1 \
        /bin/sh "$temporary_dir/codex-install.sh"
    [[ -x $CODEX_HOME_DIR/.local/bin/codex ]] ||
        die 'standalone installer did not create the expected Codex launcher'
}

detect_normal_user

if [[ $mode == check ]]; then
    [[ $EUID -eq 0 ]] || die 'the complete installation check must run as root (use sudo)'
    check_installation
    exit 0
fi

print_plan
if [[ $dry_run -eq 1 ]]; then
    note 'dry run: no changes made'
    exit 0
fi

[[ $EUID -eq 0 ]] || die 'configuration must run as root (use sudo)'
package_is_installed || die 'install the codex-isolation Arch package first'
[[ -d $INSTALLED_ASSET_DIR ]] || die "packaged assets are missing: $INSTALLED_ASSET_DIR"
[[ -x $INSTALLED_LAUNCHER ]] || die "packaged launcher is missing: $INSTALLED_LAUNCHER"

systemd-sysusers /usr/lib/sysusers.d/codex-isolation.conf
systemd-tmpfiles --create /usr/lib/tmpfiles.d/codex-isolation.conf
validate_codex_account

usermod --append --groups "$WORK_GROUP" "$normal_user"
usermod --append --groups "$WORK_GROUP" "$CODEX_USER"

for directory in \
    "$CODEX_HOME_DIR/.codex" \
    "$CODEX_DOTFILES_STATE" \
    "$CODEX_HOME_DIR/.ssh" \
    "$CODEX_HOME_DIR/.local" \
    "$CODEX_HOME_DIR/.local/bin" \
    "$CODEX_HOME_DIR/.local/share" \
    "$CODEX_HOME_DIR/.config" \
    "$CODEX_HOME_DIR/.config/git" \
    "$CODEX_PROJECTS"; do
    require_real_directory_or_absent "$directory"
done

for target in \
    "$CODEX_HOME_DIR/.config/git/config" \
    "$CODEX_HOME_DIR/.config/git/config.local"; do
    [[ ! -L $target ]] || die "managed Codex file must not be a symlink: $target"
done

install -d -o "$CODEX_USER" -g "$WORK_GROUP" -m 0750 "$CODEX_HOME_DIR"
install -d -o "$CODEX_USER" -g "$WORK_GROUP" -m 2770 \
    "$CODEX_PROJECTS" "$CODEX_HOME_DIR/.codex" "$CODEX_DOTFILES_STATE"
setfacl -m 'u::rwx,g::rwx,m::rwx,o::---,d:u::rwx,d:g::rwx,d:m::rwx,d:o::---' \
    "$CODEX_PROJECTS" "$CODEX_HOME_DIR/.codex" "$CODEX_DOTFILES_STATE"
/usr/bin/codex-share-project "$CODEX_PROJECTS"

# The dotfiles profile has a distinct CODEX_HOME so the ordinary Remote
# Control daemon cannot discover or become the writer for its threads. Seed
# credentials and user preferences once; subsequent changes remain private to
# each profile unless the user deliberately synchronizes them.
if [[ -f $CODEX_HOME_DIR/.codex/auth.json && \
        ! -e $CODEX_DOTFILES_STATE/auth.json ]]; then
    install -o "$CODEX_USER" -g "$CODEX_USER" -m 0600 \
        "$CODEX_HOME_DIR/.codex/auth.json" "$CODEX_DOTFILES_STATE/auth.json"
    note 'seeded dotfiles-profile authentication state'
fi
if [[ -f $CODEX_HOME_DIR/.codex/config.toml && \
        ! -e $CODEX_DOTFILES_STATE/config.toml ]]; then
    install -o "$CODEX_USER" -g "$WORK_GROUP" -m 0660 \
        "$CODEX_HOME_DIR/.codex/config.toml" "$CODEX_DOTFILES_STATE/config.toml"
    note 'seeded dotfiles-profile user configuration'
fi

install -d -o "$CODEX_USER" -g "$CODEX_USER" -m 0700 "$CODEX_HOME_DIR/.ssh"
install -d -o "$CODEX_USER" -g "$CODEX_USER" -m 0755 \
    "$CODEX_HOME_DIR/.local" \
    "$CODEX_HOME_DIR/.local/bin" \
    "$CODEX_HOME_DIR/.local/share" \
    "$CODEX_HOME_DIR/.config" \
    "$CODEX_HOME_DIR/.config/git"

chgrp -R "$WORK_GROUP" "$dotfiles_dir"
find "$dotfiles_dir" -type d -exec chmod g+rws {} +
find "$dotfiles_dir" -type f -exec chmod g+rw {} +
find "$dotfiles_dir" -type d -exec setfacl -m 'd:g::rwx,d:m::rwx' {} +

# OpenSSH rejects a user config that is writable by group or other. Keep the
# tracked .ssh tree readable but not writable by the shared Codex group, and
# remove its inherited default ACL so replacement files stay strict.
dotfiles_ssh_dir="$dotfiles_dir/home/.ssh"
if [[ -e $dotfiles_ssh_dir ]]; then
    [[ -d $dotfiles_ssh_dir && ! -L $dotfiles_ssh_dir ]] || \
        die "dotfiles SSH path is not a real directory: $dotfiles_ssh_dir"
    find "$dotfiles_ssh_dir" -xdev -type d -exec chmod go-w {} +
    find "$dotfiles_ssh_dir" -xdev -type d -exec setfacl -k {} +
    find "$dotfiles_ssh_dir" -xdev -type f -exec chmod go-w {} +
fi

install -o "$CODEX_USER" -g "$CODEX_USER" -m 0644 \
    "$INSTALLED_ASSET_DIR/git-config" "$CODEX_HOME_DIR/.config/git/config"
if [[ ! -e $CODEX_HOME_DIR/.config/git/config.local ]]; then
    install -o "$CODEX_USER" -g "$CODEX_USER" -m 0644 /dev/null \
        "$CODEX_HOME_DIR/.config/git/config.local"
fi

normal_git_name=$(canonical_dotfiles_git_value user.name) || \
    die "the canonical dotfiles Git config has no user.name"
normal_git_email=$(canonical_dotfiles_git_value user.email) || \
    die "the canonical dotfiles Git config has no user.email"
[[ -n $normal_git_name ]] || die "the canonical dotfiles Git user.name is empty"
[[ -n $normal_git_email ]] || die "the canonical dotfiles Git user.email is empty"
run_as_user_from_home "$CODEX_USER" "$CODEX_HOME_DIR" env \
    HOME="$CODEX_HOME_DIR" XDG_CONFIG_HOME="$CODEX_HOME_DIR/.config" \
    git config --file "$CODEX_HOME_DIR/.config/git/config.local" \
    --replace-all user.name "$normal_git_name"
run_as_user_from_home "$CODEX_USER" "$CODEX_HOME_DIR" env \
    HOME="$CODEX_HOME_DIR" XDG_CONFIG_HOME="$CODEX_HOME_DIR/.config" \
    git config --file "$CODEX_HOME_DIR/.config/git/config.local" \
    --replace-all user.email "$normal_git_email"

add_safe_directory "$normal_user" "$normal_home" \
    "$normal_home/.config/git/config.local" "$CODEX_PROJECTS/*"
add_safe_directory "$CODEX_USER" "$CODEX_HOME_DIR" \
    "$CODEX_HOME_DIR/.config/git/config.local" "$CODEX_PROJECTS/*"
add_safe_directory "$CODEX_USER" "$CODEX_HOME_DIR" \
    "$CODEX_HOME_DIR/.config/git/config.local" "$dotfiles_dir"

temporary_dir=$(mktemp -d)
trap 'rm -rf -- "$temporary_dir"' EXIT

printf 'NORMAL_USER=%q\nNORMAL_HOME=%q\nCODEX_USER=%q\nCODEX_PROJECTS=%q\nDOTFILES_DIR=%q\n' \
    "$normal_user" "$normal_home" "$CODEX_USER" "$CODEX_PROJECTS" "$dotfiles_dir" \
    >"$temporary_dir/codex-isolation.conf"
install -o root -g root -m 0644 "$temporary_dir/codex-isolation.conf" \
    /etc/codex-isolation.conf

printf '%s ALL=(root) NOPASSWD: %s *\n' \
    "$normal_user" "$INSTALLED_LAUNCHER" >"$temporary_dir/codex-isolation.sudoers"
chmod 0440 "$temporary_dir/codex-isolation.sudoers"
visudo -cf "$temporary_dir/codex-isolation.sudoers"
install -o root -g root -m 0440 "$temporary_dir/codex-isolation.sudoers" \
    /etc/sudoers.d/codex-isolation

# Newer Codex releases shorten the default control socket with a symlink to
# /tmp/codex-daemon-UID. Bind only that directory across private /tmp mounts.
# The UID is host-specific, so generate these rules after account validation.
socket_dir="/tmp/codex-daemon-$(id -u "$CODEX_USER")"
require_real_directory_or_absent "$socket_dir"
printf 'd %s 0700 %s %s -\n' "$socket_dir" "$CODEX_USER" "$CODEX_USER" \
    >"$temporary_dir/codex-isolation-sockets.conf"
install -o root -g root -m 0644 "$temporary_dir/codex-isolation-sockets.conf" \
    /etc/tmpfiles.d/codex-isolation-sockets.conf
systemd-tmpfiles --create /etc/tmpfiles.d/codex-isolation-sockets.conf
printf '[Service]\nBindPaths=%s\n' "$socket_dir" \
    >"$temporary_dir/socket-directory.conf"
install -D -o root -g root -m 0644 "$temporary_dir/socket-directory.conf" \
    /etc/systemd/system/codex-remote.service.d/socket-directory.conf

systemctl daemon-reload

if [[ $activate -eq 1 ]]; then
    activate_launcher
fi

if [[ $install_standalone -eq 1 ]]; then
    install_managed_codex "$temporary_dir"
fi

if [[ ! -x $CODEX_HOME_DIR/.local/bin/codex && ! -x /usr/bin/codex ]]; then
    die 'no Codex provider is installed; rerun with --install-standalone'
fi

note
note 'Configuration complete.'
note 'Open a new login session if group membership was newly added.'
note 'Next checks:'
note '  sudo codex-isolation-configure --check'
note '  codex-isolationctl version'
note '  codex-isolationctl probe'
