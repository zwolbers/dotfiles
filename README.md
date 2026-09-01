# dotfiles

Typical dotfiles repo managed with GNU Stow. Nothing special.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/zwolbers/dotfiles/master/install.sh | bash
```

The install script creates `~/Projects/` if needed, clones this repo to `~/Projects/dotfiles` over HTTPS when missing, runs `make home nvim`, and then offers to switch the local `origin` remote to SSH.

Prereqs: `git`, `make`, `stow`, `curl`, and `nvim`.

For automation, `DOTFILES_REMOTE=ssh` switches to SSH without prompting and `DOTFILES_REMOTE=https` keeps HTTPS without prompting.

```sh
curl -fsSL https://raw.githubusercontent.com/zwolbers/dotfiles/master/install.sh | DOTFILES_REMOTE=ssh bash
```

```sh
curl -fsSL https://raw.githubusercontent.com/zwolbers/dotfiles/master/install.sh | DOTFILES_REMOTE=https bash
```

## Manual Setup

```sh
make home nvim
```

`make home` stows [`home/`](home/) into `$HOME` and creates machine-local copies of `*.local` templates if missing.

`make nvim` installs `vim-plug` and runs `PlugInstall`.

## tmux

The tmux config is self-contained. It does not use TPM or any runtime plugin manager.

The inlined defaults and bindings are derived from these upstream projects:

- `tmux-sensible`: https://github.com/tmux-plugins/tmux-sensible
- `tmux-pain-control`: https://github.com/tmux-plugins/tmux-pain-control

Clipboard integration now relies on tmux's built-in `set-clipboard external` support instead of `tmux-yank`.

## Isolated Codex account

The Arch package, host-specific provisioner, security model, and audit notes
live in [`codex-isolation/`](codex-isolation/README.md). The standalone Codex
release and runtime state remain outside Pacman's ownership.
