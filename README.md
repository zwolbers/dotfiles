# dotfiles

Typical dotfiles repo managed with GNU Stow. Nothing special.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/zwolbers/dotfiles/master/install.sh | bash
```

The install script creates `~/Projects/` if needed, clones this repo to `~/Projects/dotfiles` over HTTPS when missing, runs `make home nvim tmux`, and then offers to switch the local `origin` remote to SSH.

Prereqs: `git`, `make`, `stow`, `curl`, `nvim`, and `tmux`.

For automation, `DOTFILES_REMOTE=ssh` switches to SSH without prompting and `DOTFILES_REMOTE=https` keeps HTTPS without prompting.

```sh
curl -fsSL https://raw.githubusercontent.com/zwolbers/dotfiles/master/install.sh | DOTFILES_REMOTE=ssh bash
```

```sh
curl -fsSL https://raw.githubusercontent.com/zwolbers/dotfiles/master/install.sh | DOTFILES_REMOTE=https bash
```

## Manual Setup

```sh
make home nvim tmux
```

`make home` stows [`home/`](home/) into `$HOME` and creates machine-local copies of `*.local` templates if missing.

`make nvim` and `make tmux` set up the package managers for each tool.
