USR ?= $(USER)

ifeq ($(USR),)
$(error Incorrect input. Make sure to input user.)
endif

ifeq ($(USR),CI)
HOME=/home/runner/work/dotfiles/dotfiles
SOURCE_DIR=$(HOME)
BUILD_DIR=$(SOURCE_DIR)
CONFIG=$(HOME)/.config
else
SOURCE_DIR=$(HOME)/repos
BUILD_DIR=$(SOURCE_DIR)/dotfiles
CONFIG=$(HOME)/.config
endif

help:
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-30s\033[0m %s\n", $$1, $$2}'

args: ## Print all args
	@echo "USR=$(USR)"
	@echo "HOME=$(HOME)"
	@echo "SOURCE_DIR=$(SOURCE_DIR)"
	@echo "BUILD_DIR=$(BUILD_DIR)"
	@echo "CONFIG=$(CONFIG)"

i3-args: ## Check mousepad name
	@/bin/bash -c '\
		printf "Setting mousepad\n\n"; \
		xinput; \
		echo -n "- enter the value of the mousepad from the above output: "; \
		read answer; \
		xinput set-prop "$$answer" "libinput Tapping Enabled" 1; \
		xinput set-prop "$$answer" "libinput Natural Scrolling Enabled" 1'
		# Making it persistent and computer unique; \
		cp "$(BUILD_DIR)"/i3mousepad "$(HOME)"/.i3mousepad
		printf 'Add these two lines to ~/.i3mousepad\n'
		@echo "xinput set-prop 'NAME_OF_MOUSE_PAD' 'libinput Tapping Enable' 1"
		@echo "xinput set-prop 'NAME_OF_MOUSE_PAD' 'libinput Natural Scrolling Enabled' 1"

os-check: ## Check what OS is installed
	@uname -a

base-dir: ## Setup base directories
	@printf '\nSetting up base directories\n\n'
	@mkdir -p $(HOME)/repos $(HOME)/repos/work $(HOME)/repos/privat $(HOME)/scripts $(HOME)/downloads $(CONFIG) $(CONFIG)/clangd $(CONFIG)/lazygit $(CONFIG)/i3 $(CONFIG)/dunst $(HOME)/.local/bin $(CONFIG)/systemd/user

base-apt-pkr: ## Install packages for base Ubuntu, e.g., WSL
	@printf '\nApt installs\n\n'
	@if [ "$(USR)" != "CI" ]; then \
		sudo apt upgrade --yes; \
		sudo apt update --yes; \
		sudo add-apt-repository ppa:git-core/ppa --yes; \
		sudo apt install --yes \
			zsh \
		    eza \
			golang-go \
		    git-delta \
		    bat \
			curl \
			bat \
			ripgrep \
			xsel \
			maim \
			xclip \
			fzf \
			gdb \
			neofetch \
			snap \
			ninja-build gettext libtool libtool-bin autoconf automake cmake g++ pkg-config unzip \
			playerctl \
			npm \
			; \
		sudo npm install --global backlog.md; \
		sudo apt update --yes; \
		printf 'Packages not updated\n'; \
		sudo apt list --upgradable; \
		sudo apt autoremove --yes; \
	fi

ubuntu-pkr: ## Install packages for Ubuntu
	@printf '\nApt installs\n\n'
	@if [ "$(USR)" != "CI" ]; then \
		sudo apt upgrade --yes; \
		sudo apt update --yes; \
		sudo apt install --yes \
			i3 \
			zsh \
			arandr \
			dunst \
			pulseaudio \
			pavucontrol \
			brightnessctl \
			xdotool \
			; \
		sudo apt update --yes; \
		printf 'Packages not updated\n'; \
		sudo apt list --upgradable; \
		sudo apt autoremove --yes; \
	fi

arch-pkr: ## Install packges for arch
	@# Install packages
	@printf '\nParu installs\n\n'
		@paru
		@paru -Syy \
			i3-wm \
			i3lock \
			i3status \
			dmenu \
			dunst \
			xorg-xsetroot \
			zsh \
			zsh-vi-mode.plugin.zsh \
			fast-syntax-highlighting.plugin.zsh \
			arandr \
			ripgrep \
			bat \
			xsel \
			maim \
			xclip \
			cmake \
			fzf \
			neofetch \
			gdb \
			google-chrome \
			bluez \
			bluez-utils \
			pulseaudio \
			pavucontrol \
			brightnessctl \
			lazygit \
			eza \
			opencode \
			github-cli \
			npm \
			go \
			nmp \
			ttf-jetbrains-mono-nerd \
			git-delta \
			keychain \
			backlog.md
		@paru

mac-pkr: ## Install Mac packages using Homebrew
	@brew analytics off
	@HOMEBREW_ACCEPT_EULA=Y brew bundle --file=./Brewfile

zsh-shell: ## Set zsh as the shell
	@if [ "$(USR)" != "CI" ]; then \
		chsh -s $$(which zsh); \
	fi

nvim-install: ## Install the latest stable Neovim (AppImage on Linux, tarball on macOS), skipped in CI
	@if [ "$(USR)" != "CI" ]; then \
		NVIM_INSTALL_DIR=$(HOME)/.local/bin "$(BUILD_DIR)/install_neovim.sh"; \
	fi

zshhl-install: ## Set zsh syntax highlighting
	@printf 'Setting up zsh highlighting\n'
	@if [ ! -d $(SOURCE_DIR)/zsh-syntax-highlighting ]; then \
		git clone https://github.com/zsh-users/zsh-syntax-highlighting.git $(SOURCE_DIR)/zsh-syntax-highlighting; \
	fi

gnome-nord: ## Install Nord colors for Gnome
# GNOME color theme
	@printf 'Setting up Nord Gnome terminal\n'
	@if [ ! -d $(SOURCE_DIR)/nord-gnome-terminal ]; then \
		git clone https://github.com/arcticicestudio/nord-gnome-terminal.git $(SOURCE_DIR)/nord-gnome-terminal; \
	fi
	@$(SOURCE_DIR)/nord-gnome-terminal/src/nord.sh

display-i3:
	@printf 'Installing auto display rule\n'
	@sudo install -m 644 "$(BUILD_DIR)/99-display-hotplug.rules" "/etc/udev/rules.d/99-display-hotplug.rules"
	@sudo udevadm control --reload-rules
	@sudo udevadm trigger -c change -s drm

monitor-wakeup: ## Let USB keyboards behind USB-C/Thunderbolt monitors and docks wake from suspend
	@printf 'Installing monitor USB wakeup rule and sleep hook\n'
	@sudo install -m 644 "$(BUILD_DIR)/99-monitor-wakeup.rules" "/etc/udev/rules.d/99-monitor-wakeup.rules"
	@sudo install -m 755 "$(BUILD_DIR)/monitor-wakeup.sleep" "/usr/lib/systemd/system-sleep/monitor-wakeup.sleep"
	@sudo udevadm control --reload-rules
	@sudo udevadm trigger -c add -s pci --attr-match=vendor=0x8086 --attr-match=device=0x0b26
	@sudo udevadm trigger -c add -s usb --attr-match=bDeviceClass=09

base-symlink: ## Symlink dotfiles to repo
	printf 'BUILD_DIR: $(BUILD_DIR)\n'
	@printf 'Setting up symlinks\n'
	@ln -sf $(BUILD_DIR)/lazygit.yml $(CONFIG)/lazygit/config.yml
	@ln -sf $(BUILD_DIR)/user-dirs.dirs $(CONFIG)/user-dirs.dirs
	@ln -sf $(BUILD_DIR)/nvim $(CONFIG)
	@ln -sf $(BUILD_DIR)/clangd.yaml $(CONFIG)/clangd/config.yaml

wsl-symlink: ## Symlink dotfiles to repo
	@printf 'Setting up symlinks for wsl\n'
	@ln -sf $(BUILD_DIR)/wsl_zshrc $(HOME)/.zshrc

ubuntu-symlink: ## Symlink dotfiles to repo
	@printf 'Setting up symlinks for wsl\n'
	@ln -sf $(BUILD_DIR)/ubuntu_zshrc $(HOME)/.zshrc
	@ln -sf $(BUILD_DIR)/dunstrc $(CONFIG)/dunst/dunstrc
	@ln -sf $(BUILD_DIR)/i3status.conf $(CONFIG)/i3/i3status.conf
	@ln -sf $(BUILD_DIR)/i3config $(CONFIG)/i3/config
	@ln -sf $(BUILD_DIR)/kitty.conf $(CONFIG)/kitty/kitty.conf
	@ln -sf $(BUILD_DIR)/scripts/auto-extend-on-top.sh $(HOME)/.local/bin/auto-extend-on-top.sh
	@ln -sf $(BUILD_DIR)/display-hotplug.service $(CONFIG)/systemd/user/display-hotplug.service
	@ln -sf $(BUILD_DIR)/scripts/openvpn_toggle.sh $(HOME)/.local/bin/openvpn_toggle.sh
	@ln -sf $(BUILD_DIR)/openvpn-status-check.service $(CONFIG)/systemd/user/openvpn-status-check.service
	@ln -sf $(BUILD_DIR)/openvpn-status-check.timer $(CONFIG)/systemd/user/openvpn-status-check.timer
	@ln -sf $(BUILD_DIR)/gh-pr-review-check.service $(CONFIG)/systemd/user/gh-pr-review-check.service
	@ln -sf $(BUILD_DIR)/gh-pr-review-check.timer $(CONFIG)/systemd/user/gh-pr-review-check.timer
	@ln -sf $(BUILD_DIR)/backlog-todo-check.service $(CONFIG)/systemd/user/backlog-todo-check.service
	@ln -sf $(BUILD_DIR)/backlog-todo-check.timer $(CONFIG)/systemd/user/backlog-todo-check.timer
	@ln -sf $(BUILD_DIR)/opencode-dictate.service $(CONFIG)/systemd/user/opencode-dictate.service
	@ln -sf $(BUILD_DIR)/scripts/opencode2 $(HOME)/.local/bin/opencode2

arch-symlink: ## Symlink for arch
	@printf 'Setting up symlinks for arch\n'
	@ln -sf $(BUILD_DIR)/arch_zshrc $(HOME)/.zshrc
	@ln -sf $(BUILD_DIR)/xprofile $(HOME)/.xprofile
	@ln -sf $(BUILD_DIR)/xinitrc $(HOME)/.xinitrc
	@ln -sf $(BUILD_DIR)/zprofile $(HOME)/.zprofile

	@ln -sf $(BUILD_DIR)/dunstrc $(CONFIG)/dunst/dunstrc
	@ln -sf $(BUILD_DIR)/i3status.conf $(CONFIG)/i3/i3status.conf
	@ln -sf $(BUILD_DIR)/i3config $(CONFIG)/i3/config
	@ln -sf $(BUILD_DIR)/kitty.conf $(CONFIG)/kitty/kitty.conf
	@ln -sf $(BUILD_DIR)/scripts/auto-extend-on-top.sh $(HOME)/.local/bin/auto-extend-on-top.sh
	@ln -sf $(BUILD_DIR)/display-hotplug.service $(CONFIG)/systemd/user/display-hotplug.service

mac-symlink: ## Symlink dotfiles to repo
	@printf 'Setting up symlinks for Mac\n'
	@ln -sf $(BUILD_DIR)/mac_zshrc $(HOME)/.zshrc
	@ln -sf $(BUILD_DIR)/yabairc $(HOME)/.yabairc
	@ln -sf $(BUILD_DIR)/skhdrc $(HOME)/.skhdrc
	@ln -sf $(BUILD_DIR)/kitty.conf $(CONFIG)/kitty/kitty.conf
	@ln -sf $(BUILD_DIR)/sketchybar $(CONFIG)/sketchybar

copy-dirs: ## Copy files and dirs
	@printf 'Copying files\n'
	@if [ ! -f "$(HOME)/.paths" ]; then cp $(BUILD_DIR)/paths $(HOME)/.paths; fi
	@if [ ! -f "$(HOME)/.envvar" ]; then cp $(BUILD_DIR)/envvar $(HOME)/.envvar; fi
	@if [ ! -f "$(HOME)/.alias" ]; then cp $(BUILD_DIR)/alias $(HOME)/.alias; fi
	@if [ ! -f "$(HOME)/.gh_pr_exclude" ]; then cp $(BUILD_DIR)/gh_pr_exclude $(HOME)/.gh_pr_exclude; fi

finish: ## Finish the install
	@if [ "$(USR)" != "CI" ]; then \
		neofetch; \
	fi
	@printf '\nDone!\n'

wsl-install: args os-check base-dir base-apt-pkr zsh-shell nvim-install zshhl-install base-symlink wsl-symlink copy-dirs finish
	@echo "WSL install done"

arch-install: args i3-args os-check base-dir arch-pkr zsh-shell nvim-install display-i3 base-symlink arch-symlink copy-dirs finish
	@echo "Arch install done"

ubuntu-install: args i3-args os-check base-dir base-apt-pkr ubuntu-pkr zsh-shell zshhl-install gnome-nord display-i3 monitor-wakeup base-symlink ubuntu-symlink copy-dirs finish
	@echo "Ubuntu install done"

mac-install: args base-dir mac-pkr nvim-install base-symlink mac-symlink copy-dirs finish
	@echo "Mac install done"
