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
2. `~/.tmux.conf`（なければ新規作成）に下記を追記する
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

# Ctrl + h/j/k/l のペイン移動
# 今のペインが Neovim（vim / fzf）ならキーをそのまま渡し、それ以外なら tmux のペインを移動する
is_vim="ps -o state= -o comm= -t '#{pane_tty}' \
    | grep -iqE '^[^TXZ ]+ +(\\S+\\/)?g?(view|l?n?vim?x?|fzf)(diff)?$'"
bind-key -n C-h if-shell "$is_vim" 'send-keys C-h' 'select-pane -L'
bind-key -n C-j if-shell "$is_vim" 'send-keys C-j' 'select-pane -D'
bind-key -n C-k if-shell "$is_vim" 'send-keys C-k' 'select-pane -U'
bind-key -n C-l if-shell "$is_vim" 'send-keys C-l' 'select-pane -R'

# コピーモード中もペインを移動する
bind-key -T copy-mode-vi C-h select-pane -L
bind-key -T copy-mode-vi C-j select-pane -D
bind-key -T copy-mode-vi C-k select-pane -U
bind-key -T copy-mode-vi C-l select-pane -R
```

### 注意点

- tmux 内では `Ctrl + l`（画面クリア）がペイン移動に置き換わります

