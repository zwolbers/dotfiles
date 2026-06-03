# Neovim Plugin Audit

Last updated: 2026-05-25

This file records audit decisions, chosen revisions, and the implemented
migration state.

## Manager

- Use Neovim built-in `vim.pack`.
- Migrate from `init.vim` to `init.lua`.
- Do not use `lazy.nvim`; lazy-loading is not a goal here.
- Use a committed lockfile for exact plugin revisions.

## Version Selection And Audit Process

- Do not blindly use "latest".
- Preferred target is the latest reviewed revision we are willing to trust.
- If a plugin has meaningful releases, start from the latest release tag.
- If release discipline is weak or absent, choose a reviewed commit from the
  default branch instead.
- If the currently installed revision is already working and passes audit,
  prefer pinning that exact revision unless a newer fix is clearly worth the
  extra change.
- For default-branch commits, prefer some soak time instead of the newest
  possible commit unless a newer fix is required.
- Audit each chosen revision in a temporary checkout before pinning it.
- Pin the exact resolved commit via the `vim.pack` lockfile.
- Record the chosen revision and rationale in this file.

### Audit Checklist

- Check project health:
  maintainer activity, recent commits, releases/tags, CI/tests, open issue
  patterns, and whether the project appears abandoned.
- Check supply-chain shape:
  extra plugin dependencies, language host dependencies, external binaries, and
  optional add-ons that can remain disabled.
- Check code execution surfaces:
  `system()`, `jobstart()`, shell command construction, `curl`/`wget`,
  `source`, temp file execution, `:!`, writes outside the current buffer, and
  commands run automatically on startup or save.
- Check startup behavior:
  autocommands, eager plugin loading, background jobs, and event-triggered
  code paths such as `VimEnter`, `BufRead`, `BufWritePre`, and `InsertLeave`.
- Check upgrade risk:
  review the chosen revision itself and, when relevant, the diff from the last
  locally used revision.
- Prefer smaller, more legible plugins when two tools solve the same problem.

## Confirmed Keeps

- `nanotech/jellybeans.vim`
- `tpope/vim-fugitive`
- `lewis6991/gitsigns.nvim`
- `vim-airline/vim-airline`
- `vim-airline/vim-airline-themes`
- `nathanaelkane/vim-indent-guides`
- `tpope/vim-endwise`
- `tpope/vim-repeat`
- `tpope/vim-eunuch`
- `tpope/vim-obsession`

## Confirmed Removals

- `editorconfig/editorconfig-vim`
  Nvim has built-in EditorConfig support.
- `tpope/vim-commentary`
  Nvim has built-in `gc` and `gcc` commenting.
- `cespare/vim-toml`
  Nvim ships TOML runtime support.
- `mkitt/tabline.vim`
  Replaceable with built-in statusline/tabline options.
- `bronson/vim-visual-star-search`
  Visual `*` and `#` are built in now; extra recursive search workflow is not needed.
- `dhruvasagar/vim-table-mode`
  Not used.
- `rhysd/vim-clang-format`
  Replace later with native formatting approach if needed.
- `rhysd/clever-f.vim`
  Removed after trying `flash.nvim` as the active `f/F/t/T` implementation.
  Keep this note in case the focused char-highlighting workflow turns out to be
  worth revisiting later.

## Confirmed Replacements

- Replace `kien/ctrlp.vim` with `ibhagwan/fzf-lua`.
  Reason: modern Neovim fit, active project, and local toolchain already has `fzf`, `rg`, and `fd`.
- Replace `easymotion/vim-easymotion` with `folke/flash.nvim`.
  Reason: modern motion plugin with enhanced `f/F/t/T`, labels, and room to consolidate motion plugins.
- Replace `airblade/vim-gitgutter` with `lewis6991/gitsigns.nvim`.
  Reason: cleaner argv-based Git subprocess model, active Neovim-native project,
  and no current `plenary.nvim` dependency.
- Replace `bronson/vim-trailing-whitespace` with native config.
  Keep red trailing-whitespace highlighting and a trim command without keeping the plugin.
- Replace `mkitt/tabline.vim` with native `tabline` config.
  Keep numbered tab labels for quick `Ngt` navigation without plugin code.

## Planned End State

- Keep:
  `jellybeans.vim`, `vim-airline`, `vim-airline-themes`, `vim-indent-guides`,
  `gitsigns.nvim`, `vim-fugitive`, `vim-endwise`, `vim-repeat`,
  `vim-eunuch`, `vim-obsession`
- Replace:
  `ctrlp.vim` -> `fzf-lua`
  `vim-easymotion` -> `flash.nvim`
  `vim-gitgutter` -> `gitsigns.nvim`
  `vim-trailing-whitespace` -> native config
- Remove:
  `editorconfig-vim`, `vim-commentary`, `vim-clang-format`, `vim-table-mode`,
  `vim-toml`, `tabline.vim`, `vim-visual-star-search`, `clever-f.vim`

## Chosen Revisions

- `nanotech/jellybeans.vim` -> `ef83bf4dc8b3eacffc97bf5c96ab2581b415c9fa`
  (`v1.7`).
  Current installed revision equals upstream tag/HEAD.
  Pure colorscheme with no shell, job, or startup execution surface beyond
  highlight definitions.
- `vim-airline/vim-airline` -> `e40a696db0cb8ae412bceee93c94ff27091151ee`.
  Pin the current installed revision instead of jumping to `0.12`.
  Airline does have async helpers and optional extension code paths that may
  call external tools, but the currently working revision is mature, broadly
  scrutinized, and avoids an otherwise unnecessary statusline upgrade.
- `vim-airline/vim-airline-themes` -> `0e976956eb674db8a6f72fae4dda6d1277433660`.
  Pin the current installed revision.
  This is theme data, not code with meaningful execution surface, and newer
  upstream commits do not buy anything important for this config.
- `nathanaelkane/vim-indent-guides` -> `a1e1390c0136e63e813d051de2003bf0ee18ae30`.
  Current installed revision equals upstream HEAD.
  No shell execution found; runtime behavior is limited to highlight and window
  autocmd updates.
- `lewis6991/gitsigns.nvim` -> `a462f416e2ce4744531c6256252dee99a7d34a83`
  (`v2.1.0`).
  Choose the latest stable release instead of `main`, which is already 40
  commits ahead with substantial churn.
  Audit found structured argv-based `vim.system`/`uv.spawn` Git execution, no
  current `plenary.nvim` dependency, optional `gh` integration disabled by
  default, and a cleaner subprocess model than `vim-gitgutter`.
- `tpope/vim-fugitive` -> `61b51c09b7c9ce04e821f6cf76ea4f6f903e3cf4`.
  Pin the current installed revision.
  Fugitive has the largest execution surface of the kept plugins because it
  shells out to Git extensively, but the maintainer/repo trust is high and this
  specific revision is already in use and stable locally.
- `tpope/vim-endwise` -> `eab530110d7a0d985902a3964894816b50dbf31a`.
  Pin the current installed revision.
  Later upstream change is a narrow zsh fix; no need to take extra churn unless
  that exact behavior is needed.
- `tpope/vim-repeat` -> `65846025c15494983dafe5e3b46c8f88ab2e9635`.
  Current installed revision equals upstream HEAD.
  Tiny glue plugin; no shell execution found.
- `tpope/vim-eunuch` -> `e86bb794a1c10a2edac130feb0ea590a00d03f1e`.
  Current installed revision equals upstream HEAD.
  This plugin intentionally wraps filesystem and shell-adjacent operations, but
  it is small, mature, and explicit about when those commands run.
- `tpope/vim-obsession` -> `ed9dfc7c2cc917ace8b24f4f9f80a91e05614b63`.
  Current installed revision equals upstream HEAD.
  The runtime-safety improvements are older than this commit, but HEAD only adds
  documentation churn on top of already-audited temp-file session handling.
- `ibhagwan/fzf-lua` -> `33fe4b6f0c817c4d99a7baeea82c4d17e57efd64`.
  New plugin, so do not inherit "whatever is installed".
  Chosen as the newest reviewed commit before later May churn, while still
  including the Linux `sendfile` hang fix; keep configuration lean and rely only
  on the already-installed `fzf`, `rg`, and `fd` toolchain.
- `folke/flash.nvim` -> `3be9bf7e85550045ec576379a0c45aac144d0438`.
  New plugin with a small runtime surface and no shell execution in normal use.
  Chosen over the older `v2.1.0` tag because it keeps a later Neovim
  compatibility fix while still being narrow, well-soaked, and low-churn.

## Security Notes

- Commit `nvim-pack-lock.json`.
- Treat `init.lua` as the reviewed plugin list and `nvim-pack-lock.json` as the
  generated `vim.pack` state that records the exact installed revisions.
- Prefer removing plugins that duplicate built-in Neovim features.
- Remove `set exrc`.
- Keep session autoloading only when no file arguments were passed.
- Do not auto-source repo-local `Session.vim` files from the working tree.
- Replace repo-local session autoloading with a custom loader that reads a
  per-project session file stored outside the repo, under Nvim state/data.
- This avoids executing a malicious `Session.vim` that arrived via checkout.
- Planned session workflow:
  `:SessionStart` starts `vim-obsession` on the computed external session path.
  `:SessionStop` stops `vim-obsession`.
  `:SessionDelete` must stop `vim-obsession` first, then delete the computed
  external session file for the current working directory.
- Keep `fzf-lua` lean unless icons are wanted; `nvim-web-devicons` should stay optional.

## Current State

- Revision audit complete.
- `init.vim` removed and replaced with `init.lua`.
- `vim.pack` migration applied with exact commit pins in config.
- `nvim-pack-lock.json` generated and matches the audited revisions.
- `vim-gitgutter` replaced with `gitsigns.nvim`, initially using upstream
  defaults for behavior evaluation.
- Repo-local session autoloading removed; external per-project sessions
  implemented with `:SessionStart`, `:SessionStop`, and `:SessionDelete`.
- `CtrlP` compatibility command now delegates to `fzf-lua`.
- Native trailing-whitespace highlighting and trimming implemented.
- Native numbered tabline implemented.
- `clever-f.vim` removed after switching the active char-motion workflow to
  `flash.nvim`.
