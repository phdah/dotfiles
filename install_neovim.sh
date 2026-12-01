#!/bin/bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VERSION="${NVIM_VERSION:-latest}"

os="$(uname -s)"
arch="$(uname -m)"

case "$os" in
    Linux)
        case "$arch" in
            x86_64) asset="nvim-linux-x86_64.appimage" ;;
            aarch64|arm64) asset="nvim-linux-arm64.appimage" ;;
            *) echo "Unsupported Linux architecture: $arch" >&2; exit 1 ;;
        esac
        ;;
    Darwin)
        case "$arch" in
            arm64) asset="nvim-macos-arm64.tar.gz" ;;
            x86_64) asset="nvim-macos-x86_64.tar.gz" ;;
            *) echo "Unsupported macOS architecture: $arch" >&2; exit 1 ;;
        esac
        ;;
    *)
        echo "Unsupported OS: $os (use WSL on Windows)" >&2
        exit 1
        ;;
esac

if [ "$VERSION" = "latest" ]; then
    url="https://github.com/neovim/neovim/releases/latest/download/$asset"
else
    url="https://github.com/neovim/neovim/releases/download/$VERSION/$asset"
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

echo "Downloading Neovim $VERSION for $os/$arch: $asset"
curl -fL --progress-bar "$url" -o "$tmp/$asset"

if [ -n "${NVIM_INSTALL_DIR:-}" ]; then
    bin_dir="$NVIM_INSTALL_DIR"
elif [ -w /usr/local/bin ]; then
    bin_dir="/usr/local/bin"
else
    bin_dir="$HOME/.local/bin"
fi
mkdir -p "$bin_dir"

case "$asset" in
    *.appimage)
        install -m 0755 "$tmp/$asset" "$bin_dir/nvim"
        ;;
    *.tar.gz)
        tar -xzf "$tmp/$asset" -C "$tmp"
        install -m 0755 "$tmp/${asset%.tar.gz}/bin/nvim" "$bin_dir/nvim"
        ;;
esac

version_output="$("$bin_dir/nvim" --version)"
printf '%s\n' "${version_output%%$'\n'*}"
echo "Installed Neovim to $bin_dir/nvim"

if [ -d "$REPO_DIR/nvim" ]; then
    mkdir -p "$HOME/.config"
    target="$HOME/.config/nvim"
    if [ -L "$target" ] || [ ! -e "$target" ]; then
        ln -sfn "$REPO_DIR/nvim" "$target"
        echo "Linked $target -> $REPO_DIR/nvim"
    else
        echo "Keeping existing $target (not a symlink)"
    fi
fi
