BASHRC_LOCAL := home/.bashrc.local
BASHRC_LOCAL_TEMPLATE := home/.bashrc.local.example
GIT_CONFIG_LOCAL := home/.config/git/config.local
GIT_CONFIG_LOCAL_TEMPLATE := home/.config/git/config.local.example
AGENT_SKILLS_TARGET := $(HOME)/.agents/skills

home: codex | $(BASHRC_LOCAL) $(GIT_CONFIG_LOCAL)
	# --adopt and --restow seem to conflict; call stow twice
	stow --no-folding --target=$(HOME) --adopt home
	stow --no-folding --target=$(HOME) --restow home
	# Codex treats each skill directory as a package and ignores a symlinked SKILL.md.
	# Keep the parent real so Stow folds each skill directory into one symlink.
	mkdir -p $(AGENT_SKILLS_TARGET)
	stow --target=$(HOME) --restow agents


codex:
	stow --no-folding --target=$(HOME) --restow codex


clean:
	stow --no-folding --target=$(HOME) --delete home
	stow --target=$(HOME) --delete agents
	stow --no-folding --target=$(HOME) --delete codex
	@rmdir "$(AGENT_SKILLS_TARGET)" "$(HOME)/.agents" 2>/dev/null || true


nvim: | $(HOME)/.local/share/nvim/site/autoload/plug.vim
$(HOME)/.local/share/nvim/site/autoload/plug.vim:
	curl -sSfLo $@ --create-dirs https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim
	nvim +PlugInstall +qall

$(BASHRC_LOCAL):
	cp $(BASHRC_LOCAL_TEMPLATE) $@

$(GIT_CONFIG_LOCAL):
	cp $(GIT_CONFIG_LOCAL_TEMPLATE) $@

.PHONY: default home clean codex nvim
