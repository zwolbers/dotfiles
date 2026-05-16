# dotfiles

Typical dotfiles repo managed with GNU Stow. Nothing special.

## Setup

```sh
make home
make nvim
make tmux
```

`make home` stows [`home/`](home/) into `$HOME` and creates machine-local copies of `*.local` templates if missing.

`make nvim` and `make tmux` set up the package managers for each tool.
