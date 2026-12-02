#!/usr/bin/env bash

# NOTE: node is required by package.json (puppeteer, svg-term-cli)
# puppeteer 26 requires node >= 22.12 — compared here so an old node stops at install time.
node_ver=$(node -v 2>/dev/null | sed 's/^v//')
if [ -z "$node_ver" ] || [ "$(printf '22.12\n%s\n' "$node_ver" | sort -V | head -n1)" != "22.12" ]; then
  echo "需要 node >= 22.12（puppeteer 26），現值 ${node_ver:-未安裝}"
  exit 1
fi

if nvim --version | head -n1 | grep -qE 'v0\.(1[1-9]|[2-9])'; then
  :  # nvim >= 0.11 (required for vim.lsp.config API)
else
  echo "expected nvim >= 0.11, aborting..."
  exit 1
fi

# pynvim is only needed by python remote plugins, and this config defines none.
# `pip3` can also point at a different interpreter than nvim uses (here 3.14 vs
# the 3.12 site-packages that hold pynvim), so this is a note, not a gate.
if ! python3 -c 'import pynvim' >/dev/null 2>&1; then
  echo "note: python3 has no pynvim — python remote plugins stay off (none are configured)"
fi

if tmux -V | grep -qE '[3-9]\.[5-9]'; then
  :  # tmux >= 3.5
else
  echo "expected tmux >= 3.5, aborting..."
  exit 1
fi

if ! which rg > /dev/null; then
  echo "rg not found, aborting..."
  exit 1
fi

if ! which fdfind > /dev/null; then
  echo "fdfind not found, aborting..."
  exit 1
fi

if ! which fzf > /dev/null; then
  echo "fzf not found, aborting..."
  exit 1
fi

mkdir -p ~/.config/nvim

rm -rf \
  ~/.config/nvim/init.lua \
  ~/.config/nvim/lua \
  ~/.config/nvim/snippets \
  ~/.tmux.conf \
  ~/.config/kitty/kitty.conf \
  ~/.config/ghostty/config.ghostty \
  ~/.config/nvim/ftdetect \
  ~/.config/nvim/ftplugin \
  ~/.config/nvim/syntax

ln -s `pwd`/vimrc.lua ~/.config/nvim/init.lua
ln -s `pwd`/nvim.d ~/.config/nvim/lua
ln -s `pwd`/ftdetect ~/.config/nvim/ftdetect
ln -s `pwd`/ftplugin ~/.config/nvim/ftplugin
ln -s `pwd`/syntax ~/.config/nvim/syntax
ln -s `pwd`/snippets ~/.config/nvim/snippets
ln -s `pwd`/tmux.conf ~/.tmux.conf
for app in kitty ghostty; do
  if [ ! -d ~/.config/$app ]; then
    mkdir -p ~/.config/$app
    echo "created ~/.config/$app (it did not exist); linking its config below"
  fi
done
ln -s `pwd`/kitty.conf ~/.config/kitty/kitty.conf
ln -s `pwd`/ghostty.conf ~/.config/ghostty/config.ghostty

echo "Symlinks done"

if ! which open-project 1>/dev/null 2>&1; then
  sourceLine="export PATH=\"\$PATH:`pwd`/bin\""
  [ -f ~/.bashrc ] && echo $sourceLine >> ~/.bashrc
  [ -f ~/.zshrc ] && echo $sourceLine >> ~/.zshrc
  echo "RC files Done"
fi

if tmux info >/dev/null 2>&1; then
  tmux source-file ~/.tmux.conf
  echo "Reload tmux done"
else
  echo "提示：tmux 尚未啟動，啟動後執行 tmux source-file ~/.tmux.conf"
fi
