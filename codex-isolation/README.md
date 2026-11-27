# Isolated Codex account

This directory deploys Codex as the dedicated `codex` Unix user without
replacing the normal interactive account. It intentionally uses the host's Arch
toolchain and Codex's own sandbox inside a small systemd filesystem boundary.

An Arch package owns the static policy and launchers. A separate idempotent
configurator applies host-specific account membership, ACLs, Git settings,
sudoers policy, and optional launcher activation. OpenAI's standalone Codex
installation and everything under `/home/codex` remain runtime state rather
than Pacman-owned files.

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
codex-isolationctl doctor --summary
sudo codex-isolation-configure --check
codex-isolationctl probe normal
codex-isolationctl probe dotfiles
```

The official installer is downloaded from
`https://chatgpt.com/codex/install.sh`, then run as `codex` with
`CODEX_HOME=/home/codex/.codex` and
`CODEX_INSTALL_DIR=/home/codex/.local/bin`.

Move a repository into `/home/codex/Projects`, then normalize its existing
contents because a rename preserves the old group and modes:

```sh
mv ~/Projects/example /home/codex/Projects/
codex-share-project /home/codex/Projects/example
```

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

## Portable Codex preferences

[`../codex/.codex/config.toml`](../codex/.codex/config.toml) is the canonical,
Stow-compatible source for non-secret personal preferences. Conventional
machines receive it as `~/.codex/config.toml`; the isolation package installs
the same file as `/etc/codex/config.toml`, where it applies to both isolated
profiles. Authentication, transcripts, databases, logs, and other runtime
state must not be added to the Stow package. Ordinary preferences do not need a
plugin.

## Remote Control acceptance test

As of 2026-09-01, the [official Remote guide](https://learn.chatgpt.com/docs/remote)
documents the ChatGPT mobile workflow with connected macOS and Windows hosts.
Codex CLI 0.152.0 labels its direct `remote-control` command experimental but
provides start, stop, and short-lived manual pairing operations on Linux. Treat
the direct Linux path as a host acceptance test until OpenAI documents it as a
supported host workflow.

The isolated 0.152.0 setup has been accepted by two Android devices using
manual pairing codes, with both devices remaining connected. A
host-versus-isolated connectivity comparison also confirmed that public HTTPS
works from the profile while an otherwise reachable Tailscale peer is dropped.
Keep these as acceptance tests on each machine because both Remote Control and
the host's tailnet details can change.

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

Stop it with `codex-isolationctl remote-stop`. Re-run the acceptance test after
Codex updates because the command remains experimental. The unit is installed
but neither started nor enabled automatically.

If pairing reports a missing `app-server-control.sock` while the service is
active, check whether that path is a symlink into `/tmp/codex-daemon-<uid>`.
Codex 0.167.0 uses that location, which separate private `/tmp` mounts hide
unless the socket directory is bound into both environments. The configurator
creates a host-specific systemd drop-in and a tmpfiles rule for this bind.
After upgrading from an older isolation package, run
`sudo codex-isolation-configure`, then restart the existing service with
`sudo systemctl restart codex-remote.service` before pairing again.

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

For a policy change, bump `pkgrel` (or `pkgver`), refresh the source checksums,
build, and install the new package. Rerun the configurator only when copied
home assets or host-specific policy changed:

```sh
make codex-isolation-checksums
make codex-isolation-package
sudo pacman -U ./codex-isolation/dist/codex-isolation-0.1.0-17-any.pkg.tar
sudo codex-isolation-configure

codex-isolationctl update
codex-isolationctl doctor --summary
make codex-isolation-check
```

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
writes, the hidden Tailscale socket, unprivileged user namespaces, and a nested
Codex bubblewrap command. The dotfiles variant additionally confirms that the
one explicit repository bind is readable and writable while the rest of the
normal home remains hidden.
