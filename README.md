## Installation
### 1. Install Nerd Font To Show FileIcon
```sh
brew install font-hack-nerd-font
```
### 2. Set The Font To Your Terminal Setting

### 3. Clone This Into Your Config Directory
If your pc is mac, run `git clone ~~~` at `~/.config`!! 

## tmux 連携

`Ctrl + h/j/k/l` で、Neovim の分割と tmux のペインを区別せずに移動できます（`lua/plugins/tmux.lua`）。

### 手順

1. Neovim を一度起動し、`vim-tmux-navigator` を取得する
2. `~/.tmux.conf` に下記を追記する
3. `tmux source-file ~/.tmux.conf` で反映する

### `~/.tmux.conf`

```tmux
# 外部（AI など）によるファイル変更を Neovim に反映するために必要
set -g focus-events on

# Esc の遅延を減らす
set -sg escape-time 10

# True Color（色を正しく表示する）。Ghostty 以外なら xterm-ghostty を外側の $TERM に変える
set -g default-terminal "tmux-256color"
set -as terminal-features ",xterm-ghostty:RGB"

# Ctrl + h/j/k/l のペイン移動。
# lazy.nvim が取得したプラグインを読み込むので、TPM（tmux のプラグイン管理ツール）は不要
run-shell ~/.local/share/nvim/lazy/vim-tmux-navigator/vim-tmux-navigator.tmux
```

### 注意点

- tmux 内では `Ctrl + l`（画面クリア）がペイン移動に置き換わります
- tmux 側では `Ctrl + \`（直前のペインへ移動）も割り当てられます


