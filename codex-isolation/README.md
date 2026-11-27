# Isolated Codex account

This directory deploys Codex as the dedicated `codex` Unix user without
replacing the normal interactive account. It intentionally uses the host's Arch
toolchain and Codex's own sandbox inside a small systemd filesystem boundary.

An Arch package owns the static policy and launchers. A separate idempotent
configurator applies host-specific account membership, ACLs, Git settings,
sudoers policy, and optional launcher activation. OpenAI's standalone Codex
installation and everything under `/home/codex` remain runtime state rather
than Pacman-owned files.

For daily use, start with [Project workflows](#project-workflows). For host
maintenance, see [Configuration ownership](#configuration-ownership),
[Updating and auditing](#updating-and-auditing), and
[Rollback and removal](#rollback-and-removal).

## Security invariants

| Launch mode | Working tree | Codex state | Normal home |
| --- | --- | --- | --- |
| `codex-isolated` (activated as `codex`) | `/home/codex/Projects` | `/home/codex/.codex` | hidden |
| `codex-dotfiles` | `<normal-home>/Projects/dotfiles` | `/home/codex/.codex-dotfiles` | only that exact repository is exposed |
| Remote Control service | `/home/codex/Projects` | `/home/codex/.codex` | hidden |

Every mode runs as `codex`, binds `/home/codex` read/write, and gets a private
`/tmp`. Only `/tmp/codex-daemon-<codex-uid>` is bound from the host into each
mode, so Codex's shortened Unix socket symlinks resolve across sessions. This
directory is owned by `codex` with mode `0700`; socket names still depend on
the profile's separate `CODEX_HOME`. `ProtectHome=tmpfs` hides other home
directories. `ProtectSystem=strict`
makes the system tree read-only, while the project/home bind remains writable.
The outer profile deliberately avoids syscall filters, namespace restrictions,
and PID isolation so Codex's own bubblewrap sandbox continues to work.

`NoNewPrivileges=yes` prevents processes from gaining privileges through
setuid/setgid executables or file capabilities. Leave `RestrictSUIDSGID`
disabled: its syscall filter blocks `openat2()`, which modern bubblewrap
requires. With that filter enabled, even a sandboxed `pwd` can fail with
`bwrap: Can't open source /: Function not implemented`, causing routine
commands to request execution outside Codex's sandbox. Disabling the filter
allows the `codex` account to set setuid/setgid bits on files it owns; the
account, filesystem, and privilege-gain boundaries remain in effect.
The isolation probe checks both `NoNewPrivileges` and a nested Codex sandbox.
After changing this policy, restart `codex-remote.service` and reopen terminal
Codex sessions. Running processes retain their inherited syscall filters.

The separate dotfiles state root is an intentional ownership boundary. Codex's
local app-server daemon is shared by clients using the same `CODEX_HOME`; using
different roots prevents the ordinary Remote Control daemon from discovering
or becoming the writer for dotfiles threads. The normal launcher and Remote
Control unit additionally make `/home/codex/.codex-dotfiles` inaccessible. An
inert mount point may remain stat-visible, but it cannot be traversed and its
state database, sessions, and other contents are unavailable.
This is profile separation within the accepted same-UID threat model, not a
defense against a deliberately hostile `codex` process.

When the Remote Control daemon's default Unix socket is ready, ordinary
session-aware commands automatically connect to it. This includes a new TUI,
`agents`, `resume`, `fork`, `queue`, `archive`, `delete`, and `unarchive`.
Android and terminal clients therefore share one app-server writer instead of
contending for a rollout file. An explicit `--remote` endpoint is preserved.
If the service is stopped, the ordinary launcher falls back to local state.
`codex-dotfiles` never makes this automatic connection and remains a local TUI
over its private state root.

The environment is rebuilt instead of inherited. In particular, it does not
forward `SSH_AUTH_SOCK`, `TMUX`, `DBUS_SESSION_BUS_ADDRESS`, or arbitrary API
tokens. A validated `TERM` and optional `COLORTERM` let the Codex TUI update its
native terminal title through the private PTY. The launcher disables
systemd-run's own title adjustment so it does not add a persistent yellow
status glyph. Before crossing the UID boundary, the normal-user wrapper marks
the active pane with a tmux user option. The `codex` process receives neither
`TMUX` nor the server socket.

Tailscale's local API socket is hidden. IPv4 tailnet addresses
`100.64.0.0/10` and the tailnet IPv6 ULA range `fd7a:115c:a1e0::/48` are denied.
The host's Tailscale DNS endpoints are narrower allow-list exceptions because
this machine's resolver uses them. Public Internet access remains available for
OpenAI, source downloads, and other normal development traffic.

This is an ambient-authority boundary, not a hostile-code boundary. All
processes running as `codex` remain one Unix security domain. In particular, a
normal Codex process and a concurrently running `codex-dotfiles` process can
interact through same-UID mechanisms. Use a container or VM if that is outside
the accepted threat model.

## What gets installed

The `codex-isolation` package declares this deliberately small host baseline:

```text
acl bash bubblewrap coreutils curl findutils git grep openssh ripgrep
shadow sudo systemd util-linux
```

`bubblewrap` therefore remains required after the transitional Arch
`openai-codex` package is removed. The package intentionally does not contain
the Codex binary: the official standalone installation remains under
`/home/codex/.codex/packages/standalone` and updates independently.

The deployment creates:

- `sysusers.d` and `tmpfiles.d` rules for `codex`, `codex-work`, and the basic
  `/home/codex` layout;
- shared group `codex-work` for the normal user and `codex`;
- setgid/default-ACL sharing on `/home/codex/Projects`, `/home/codex/.codex`,
  `/home/codex/.codex-dotfiles`, and the canonical dotfiles repository;
- package-owned launch policy and helpers under `/usr/bin` and
  `/usr/lib/codex-isolation`;
- a package-owned Remote Control unit under `/usr/lib/systemd/system`;
- host-specific sudo and launcher configuration generated by
  `codex-isolation-configure`;
- portable Codex configuration from [`../codex/.codex/config.toml`](../codex/.codex/config.toml)
  as `/etc/codex/config.toml` on isolated machines.

Authentication, sessions, logs, standalone package state, and other runtime
data stay under `/home/codex/.codex` or `/home/codex/.codex-dotfiles` and are
never committed. The configurator seeds the dotfiles profile's authentication
and user configuration once from the ordinary profile; later changes are
independent. Portable `/etc/codex/config.toml` policy applies to both profiles.
`/home/codex/.ssh` is mode `0700` and is not shared with the normal account.

## Install on another Arch machine

Build through the repository target, install the package, then provision the
detected normal account. The target uses a fresh source cache so makepkg cannot
reuse stale aliased copies:

```sh
cd ~/Projects/dotfiles
make codex-isolation-package
sudo pacman -U ./codex-isolation/dist/codex-isolation-0.1.0-17-any.pkg.tar
sudo codex-isolation-configure --install-standalone

codex-isolationctl login --device-auth
sudo codex-isolation-configure
codex-isolationctl doctor --summary
sudo codex-isolation-configure --check
codex-isolationctl probe normal
codex-isolationctl probe dotfiles
```

The second configurator run seeds missing dotfiles-profile credentials and
preferences after the initial login. Existing per-profile state is retained.

The official installer is downloaded from
`https://chatgpt.com/codex/install.sh`, then run as `codex` with
`CODEX_HOME=/home/codex/.codex` and
`CODEX_INSTALL_DIR=/home/codex/.local/bin`.

Use the [project workflows](#project-workflows) below to create or import a
repository under `/home/codex/Projects`.

Test `codex-isolated` and `codex-dotfiles` before activating the ordinary name:

```sh
sudo codex-isolation-configure --activate
hash -r
type -a codex
```

`/usr/local/bin/codex` is a host-specific symlink to the packaged isolated
launcher and shadows `/usr/bin/codex`. Changes to the canonical dotfiles
repository can immediately affect already-stowed normal-account files;
re-Stowing remains manual.

An existing Arch `openai-codex` package can remain temporarily while old
processes finish, but it is not needed after the standalone installation is
accepted. `bubblewrap` remains installed because `codex-isolation` depends on
it directly.

## Project workflows

Run these commands from your normal account's local or SSH shell after
provisioning. It must belong to `codex-work`; open a new login session if the
configurator just added that membership. Ordinary projects live under
`/home/codex/Projects`. Adding a project there requires no launcher change or
service restart, and makes it available to the isolated account.

### Start a new project

Choose an unused directory name:

```sh
mkdir /home/codex/Projects/example
codex-share-project /home/codex/Projects/example
cd /home/codex/Projects/example
git init
codex-isolated
```

The helper sets the shared group, group-write permissions, setgid directories,
and default ACLs. New files can then inherit shared access. It does not change
the files' owning user.

### Clone an existing repository

Replace `REPOSITORY_URL` with the repository's clone URL. Clone as your normal
account so Git can use that account's existing authentication:

```sh
git clone REPOSITORY_URL /home/codex/Projects/example
codex-share-project /home/codex/Projects/example
cd /home/codex/Projects/example
codex-isolated
```

The isolated account does not receive the normal account's SSH agent or Git
credential configuration. Fetch and push from your normal shell unless you
have separately provisioned isolated credentials; see [Git and SSH](#git-and-ssh).

### Move an existing working tree

Close sessions and tools using the old path, and choose a destination that does
not already exist. Move the complete checkout, including `.git`, to retain
local branches, uncommitted edits, and untracked files:

```sh
mv -- "$HOME/Projects/example" /home/codex/Projects/
codex-share-project /home/codex/Projects/example
cd /home/codex/Projects/example
git status
codex-isolated
```

A move preserves existing ownership and modes, so run the sharing helper even
when the destination directory already has default ACLs. If files belong to
another user, an administrator can run
`sudo codex-share-project /home/codex/Projects/example` to normalize that tree.

Symlinking a checkout from a hidden home directory does not expose it to the
isolated profile. Linked Git worktrees can also reference a common Git
directory outside the project; keep that directory within the shared project
root, or use a standalone clone. Update editor, build, and session paths that
still point to the checkout's old location.

### Daily work and session continuity

Open the shared checkout in your normal editor and terminal. From that
directory, run `codex-isolated`, or `codex` after activating its isolation
symlink. Local Git review, commits, fetch, and push can use your normal shell
against the same checkout; avoid simultaneous edits to the same files.

With Remote Control running, the normal launcher attaches terminal sessions
to its app server and forwards the current directory. Resume an existing
session from its project directory:

```sh
cd /home/codex/Projects/example
codex-isolated resume SESSION_ID
```

Once a client is paired, continue the corresponding normal-profile session
through Remote Control. Starting a new session creates a separate conversation.
Moving a checkout does not rewrite paths stored in earlier sessions; start a
new session at the new location if an old one still refers to the old path.

Work on the canonical dotfiles repository with its separate profile:

```sh
cd ~/Projects/dotfiles
codex-dotfiles
```

Its state and sessions remain separate from the normal Remote profile.
Project dependencies should use project-local directories or the isolated
account's home. Install system packages from the normal administrator shell;
Codex's command approval mechanism does not grant sudo privileges.

## Portable Codex preferences

[`../codex/.codex/config.toml`](../codex/.codex/config.toml) is the canonical,
Stow-compatible source for non-secret personal preferences. Conventional
machines receive it as `~/.codex/config.toml`; the isolation package installs
the same file as `/etc/codex/config.toml`, where it applies to both isolated
profiles. Authentication, transcripts, databases, logs, and other runtime
state must not be added to the Stow package. Ordinary preferences do not need a
plugin.

## Configuration ownership

| Files | Managed by | How to change them |
| --- | --- | --- |
| `/usr/bin/codex-isolated`, `/usr/bin/codex-dotfiles`, control helpers, `/usr/lib/codex-isolation/`, and the unit under `/usr/lib/systemd/system/` | Pacman | Edit the repository sources, then build and install a new isolation package. |
| `/etc/codex/config.toml` | Pacman, with backup-file handling | Edit `codex/.codex/config.toml`, rebuild, and review any `.pacnew` file when installing. These are shared defaults for both profiles. |
| `/etc/codex/requirements.toml` | Pacman | Edit `codex-isolation/requirements.toml` and rebuild. This includes the managed-update policy. |
| `/etc/codex-isolation.conf`, `/etc/sudoers.d/codex-isolation`, the socket-directory drop-in, and its rule under `/etc/tmpfiles.d/` | Configurator | Change the configurator source if needed, install the package, then rerun `sudo codex-isolation-configure`. |
| `/home/codex/.config/git/config` and selected entries in `config.local` | Configurator | Rebuild for changes to tracked Git preferences; rerun configuration to refresh copied preferences and the normal account's commit identity. |
| `/usr/local/bin/codex` activation symlink | Configurator with `--activate` | Activate explicitly, or remove only this recognized symlink when returning to another launcher. |
| `/home/codex/.codex/config.toml` and `/home/codex/.codex-dotfiles/config.toml` | Each profile's runtime configuration | Edit the appropriate profile's preferences. The dotfiles copy is seeded once; later edits are independent. |
| Standalone Codex releases, authentication, session databases, and logs under `/home/codex` | Codex runtime | Use the installed controls for updates and authentication. Keep runtime state out of Git. |

Installing a package does not rerun host provisioning. Conversely, running the
configurator does not rebuild the package or synchronize the two profiles'
existing configuration and authentication files. It can rewrite generated
files, so keep persistent host-policy changes in the configurator's source.

## Remote Control acceptance test

Verify the Linux Remote Control workflow on each host after updating Codex or
the mobile client:

- The service starts and Remote Control reports a connected state.
- A fresh manual code pairs a client, which can open a remote session.
- Previously paired clients can still connect.
- Public HTTPS works from the isolation profile while an otherwise reachable
  Tailscale peer remains blocked.

The installed system unit uses Codex's managed-daemon start/stop commands and
checks that its Unix control socket becomes ready. `RemainAfterExit` keeps the
unit active while the detached app-server and updater remain in the unit's
cgroup, `codex` UID, and outer sandbox. Codex's PID file is a JSON process
record, so the unit intentionally does not present it to systemd as a numeric
PID file:

```sh
codex-isolationctl remote-start
codex-isolationctl remote-status
codex-isolationctl pair
```

Enter the short-lived manual code in the Android Remote add flow. Additional
devices signed into the same ChatGPT account and workspace may discover the
host automatically; if not, generate a fresh code for that device. Once the
connection works reliably, make the unit boot-persistent as the normal
administrator:

```sh
sudo systemctl enable codex-remote.service
```

Stop it with `codex-isolationctl remote-stop`. The unit is installed but neither
started nor enabled automatically.

If pairing reports a missing `app-server-control.sock` while the service is
active, check whether that path is a symlink into `/tmp/codex-daemon-<uid>`.
Codex 0.167.0 uses that location, which separate private `/tmp` mounts hide
unless the socket directory is bound into both environments. The configurator
creates a host-specific systemd drop-in and a tmpfiles rule for this bind.
After upgrading from an older isolation package, run
`sudo codex-isolation-configure`, then restart the existing service with
`sudo systemctl restart codex-remote.service` before pairing again.

If the service fails to start, inspect its status and recent logs:

```sh
systemctl status codex-remote.service --no-pager --full
sudo journalctl -u codex-remote.service -b -n 60 --no-pager
```

If startup reports `Remote control is enabled on <host> but the connection is
errored`, retry the start once, then run both probes independently. This message
alone does not identify the cause of the connection failure:

```sh
sudo systemctl start codex-remote.service
codex-isolationctl probe normal
codex-isolationctl probe dotfiles
```

Keeping these commands separate lets the probes check isolation even if
Remote Control still fails. If the retry also fails, inspect the fresh logs
before making further changes. The probes validate local isolation; they do
not establish that a phone is paired or that the Remote connection is healthy.

With that unit running, ordinary commands do not need a manual transport flag:

```sh
cd /home/codex/Projects/example
codex
codex resume SESSION_ID
```

Both select the default `unix://` app-server endpoint. This automatic routing
also passes the launcher's validated current directory with `-C`, preventing
the persistent app server's `/home/codex/Projects` working directory from
becoming the workspace for a repository session. An explicit `-C`/`--cd`
override is preserved. Automatic routing does not apply to `codex-dotfiles`.

The package installs `/etc/codex/requirements.toml` with
`check_for_update_on_startup = false`. This keeps the standalone managed
updater from replacing and restarting the persistent daemon during an active
turn; portable preferences remain unchanged. Apply an update deliberately with:

```sh
codex-isolationctl update
```

If Remote Control is active, this command stops it before running the official
standalone update and restores it afterward. If the update fails, it still
attempts to restore the previously active service. A service that was already
inactive remains inactive.

## Git and SSH

The configurator installs the tracked, non-secret preferences from
`home/.config/git/config` for the isolated account. It reads `user.name` and
`user.email` from that canonical dotfiles config with its local includes
enabled, then copies only those values into Codex's private
`~/.config/git/config.local`, alongside the host-specific `safe.directory`
entries. It does not expose the normal account's full Git configuration, copy
Git credentials, forward the normal SSH agent, or create an SSH key.

Local Git operations, including commits with the normal account's identity,
work immediately. Fetch/pull/push over SSH remain a manual normal-user step
until a distinct key under `/home/codex/.ssh` is provisioned and narrowly
authorized.

OpenSSH rejects a user config that is writable by group or other. The
configurator therefore makes `home/.ssh` a deliberate exception to writable
dotfiles sharing: the isolated account can read that tracked subtree in the
dotfiles profile but cannot modify it. This also protects a stowed
`~/.ssh/config` from being rejected after configuration is rerun.

## Updating and auditing

### Choose the maintenance operation

| Change | Build and install isolation package? | Rerun configurator? | Running sessions |
| --- | --- | --- | --- |
| Standalone Codex CLI update via `codex-isolationctl update` | No | No | Finish active work first. The control command stops and restores an already-active Remote service; reopen terminal sessions to use the updated binary. |
| Packaged launchers, service, or shared Codex defaults | Yes | Only if generated host policy also changed | Reopen affected terminal sessions and restart Remote if it was running. |
| Configurator, generated socket rules, or copied Git preferences | Yes | Yes | Restart Remote and reopen sessions if launch policy changed; Git reads refreshed identity on later commands. |
| Normal account's machine-local Git identity | No | Yes, to copy that identity to the isolated account | No restart needed for later Git commands. |
| Existing per-profile Codex preferences | No | No | Reopen the affected profile's sessions; restart Remote when changing its profile's settings. |
| README or agent instructions | No | No | No installation or service restart needed. |

### Build and install policy changes

For a packaged change, bump `pkgrel` (or `pkgver`), refresh the source checksums,
build, and install the new package. Use the filename produced by the build;
the example below shows the current release:

```sh
make codex-isolation-checksums
make codex-isolation-package
sudo pacman -U ./codex-isolation/dist/codex-isolation-0.1.0-17-any.pkg.tar
```

Rerun `sudo codex-isolation-configure` when the table above calls for it.
Review any `.pacnew` file for `/etc/codex/config.toml`; a locally modified copy
can remain active instead of the package's new defaults.

After installing launcher or service hardening changes, reopen terminal Codex
sessions and restart Remote Control if it was running. Run both
`codex-isolationctl probe normal` and `codex-isolationctl probe dotfiles` from
the normal account; a successful package build does not replace these host
checks.

Routine commands should run within Codex's `workspace-write` sandbox. Network
access and writes to protected paths can still require approval under the
tracked policy. If even `pwd` fails during bubblewrap setup, diagnose that
failure before adding approval rules or changing sandbox defaults; see the
`RestrictSUIDSGID` explanation above. An approved command outside Codex's inner
sandbox still inherits the outer account and systemd boundary.

The most important files to audit are:

- [`libexec/codex-isolation-launch`](libexec/codex-isolation-launch), the only
  sudo-authorized entry point;
- [`systemd/codex-remote.service`](systemd/codex-remote.service), the persistent
  Remote Control profile;
- [`PKGBUILD`](PKGBUILD), package ownership and dependencies;
- [`install.sh`](install.sh), host-specific provisioning;
- [`../codex/.codex/config.toml`](../codex/.codex/config.toml), Codex's inner
  sandbox and approval defaults.

`codex-isolationctl probe` exercises home hiding, project and private-temp
writes, the hidden Tailscale socket, `NoNewPrivileges`, unprivileged user
namespaces, and a nested Codex bubblewrap command. The dotfiles variant
additionally confirms that the one explicit repository bind is readable and
writable while the rest of the normal home remains hidden.

## Rollback and removal

### Revert an isolation package update

Keep a previous package archive under `codex-isolation/dist/` or in a separate
backup. Choose one compatible with the installed Codex and bubblewrap versions;
reverting the isolation package does not revert either of those programs or
Codex's session data.

Close isolated terminal sessions and stop Remote Control before replacing the
package. Set `isolation_package` to the archive you intend to restore:

```sh
isolation_package=/path/to/codex-isolation-previous-any.pkg.tar
sudo systemctl stop codex-remote.service
sudo pacman -U "$isolation_package"
```

Review configuration backup files and rerun the restored configurator if its
generated policy needs to be reapplied. An older configurator may not undo
files generated by a newer release. Start Remote again if it was previously
running, reopen terminal sessions, and run both isolation probes.

### Stop selecting the isolated launcher

Close isolated sessions and stop the boot-persistent Remote service:

```sh
sudo systemctl disable --now codex-remote.service
```

Remove the activation symlink only when it resolves to the packaged isolated
launcher, then check what the normal shell will select:

```sh
if [ -L /usr/local/bin/codex ] &&
   [ "$(readlink -f -- /usr/local/bin/codex)" = /usr/bin/codex-isolated ]; then
    sudo rm -- /usr/local/bin/codex
fi
hash -r
type -a codex
```

Ensure the normal account has its own usable Codex installation if you want
to continue without the isolated launchers. Removing the activation symlink
does not install a replacement. The explicit `codex-isolated` and
`codex-dotfiles` commands remain available while the package is installed.

### Remove the isolation package

After stopping the service, closing isolated sessions, and removing the
recognized activation symlink, remove the package and the configurator's
generated policy files:

```sh
sudo pacman -R codex-isolation
sudo rm -f -- \
    /etc/codex-isolation.conf \
    /etc/sudoers.d/codex-isolation \
    /etc/tmpfiles.d/codex-isolation-sockets.conf \
    /etc/systemd/system/codex-remote.service.d/socket-directory.conf
sudo systemctl daemon-reload
```

Pacman may retain a modified `/etc/codex/config.toml` as `.pacsave`. The `codex`
account, `codex-work` membership, project permissions and ACLs, Git trust
entries, shared projects, standalone installation, authentication, and sessions
remain. Reversing those host changes is a separate administrative task; keep
the account and its files while their ownership or saved state is still needed.
