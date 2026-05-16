BASHRC_LOCAL := home/.bashrc.local
BASHRC_LOCAL_TEMPLATE := home/.bashrc.local.example

home: | $(BASHRC_LOCAL)
	# --adopt and --restow seem to conflict; call stow twice
	stow --no-folding --target=$(HOME) --adopt home
	stow --no-folding --target=$(HOME) --restow home


clean:
	stow --no-folding --target=$(HOME) --delete home


nvim: | $(HOME)/.local/share/nvim/site/autoload/plug.vim
$(HOME)/.local/share/nvim/site/autoload/plug.vim:
	curl -sSfLo $@ --create-dirs https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim
	nvim +PlugInstall +qall


tmux: | $(HOME)/.tmux/plugins/tpm
$(HOME)/.tmux/plugins/tpm:
	git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
	~/.tmux/plugins/tpm/bin/install_plugins

$(BASHRC_LOCAL):
	cp $(BASHRC_LOCAL_TEMPLATE) $@

.PHONY: default home clean nvim tmux
