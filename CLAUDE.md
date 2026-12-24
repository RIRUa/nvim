# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## 概要

`~/.config/nvim` に置く個人用 Neovim 設定（Lua 製、プラグイン管理は lazy.nvim）。ビルド・テスト・lint の仕組みはない。コメントは日本語、インデントは 4 スペース。Neovim 0.11 以降の API（`vim.lsp.config` / `vim.lsp.enable` / `client:supports_method`）を前提にしている。

## よく使うコマンド

- 構文・起動確認（ヘッドレス）: `nvim --headless "+qa"` （エラーが出なければ起動OK）
- プラグインの同期: `nvim --headless "+Lazy! sync" +qa`
- 設定内で `:Lazy` / `:Mason` / `:LspInfo`（`:checkhealth vim.lsp`）/ `:ConformInfo` で状態確認
- `lazy-lock.json` は `.gitignore` 対象（コミットされない）

## アーキテクチャ

読み込み順は `init.lua` で決まる:

1. `config.options` — 基本オプション、リーダーキー（Space）、ウィンドウ移動・折り畳みのキーマップ
2. `config.lazy` — lazy.nvim のブートストラップと `require("lazy").setup`。`{ import = "plugins" }` により `lua/plugins/*.lua` が全て自動でスペックとして読み込まれる（`change_detection` は無効、`checker` は有効）。ここでも `mapleader`（Space）/ `maplocalleader`（`\`）を設定している（`config.options` と同じ値）
3. `config.lsp` — プラグインとは独立した LSP の有効化とキーマップ

### LSP まわり（複数ファイルにまたがる）

- `lua/plugins/lsp.lua`: mason / mason-lspconfig で `lua_ls` をインストールし（`gopls` は mise で管理するため Mason の `ensure_installed` には含めない）、`vim.lsp.config("*", ...)`（blink.cmp の capabilities）と `vim.lsp.config("lua_ls", ...)` でサーバー設定を登録する（`require("lspconfig").xxx.setup()` は使わない方針）。`lazydev.nvim` で Lua の `vim.*` 補完を与える。
- `lua/config/lsp.lua`: `vim.lsp.enable({ "lua_ls", "gopls" })` で有効化し、`LspAttach` autocmd 内で「サーバーが対応している機能のみ」バッファローカルのキーマップを張る（`gd`, `gr`, `gi`, `gt`, `<leader>k`, `<leader>rn`, `<leader>ca`, `<leader>cl`, `<leader>cf`（format）, インサートの `<C-k>`）。`gopls` では保存時（`BufWritePre`）に `source.organizeImports` を適用する。補完は blink.cmp に任せており、`vim.lsp.completion` は有効化しない。0.11 標準の `grr`/`gri`/`grn`/`gra`/`grt`/`grx` は `gr` と接頭辞が衝突するため削除している。
- キーマップの接頭辞衝突に注意（`<leader>f*`=telescope、`<leader>rn`=rename、`<leader>c*`=LSP、`<leader>e`=診断の詳細表示（`config/lsp.lua`）、`<leader>u*`=UI トグル、`<leader>G*`=gotests、neo-tree は `<leader>t`/`<leader>E`/`<leader>b`）。単独で使うキーを他のキーの接頭辞にしない。
- Python（uv 前提）: `basedpyright`（型チェック・補完）と `ruff`（lint）を Mason で導入する。ルートは `uv.lock` / `pyproject.toml` / `pyrightconfig.json` / `.git` で判定し、ルート直下に `.venv/bin/python` があれば `before_init` で basedpyright の `python.pythonPath` に設定する。import 整理は ruff に任せる（`disableOrganizeImports`）、ruff の hover は basedpyright と重複するため無効化している。`uv` 本体は Mason 管理外なので別途インストールが必要。
- 新しい言語サーバーを追加する場合は、(1) `lua/config/lsp.lua` の `vim.lsp.enable` に追加、(2) 必要なら `lua/plugins/lsp.lua` の `ensure_installed` と `vim.lsp.config` に追加、の両方が必要。
- `lua/plugins/formatter.lua`: conform.nvim（Lua は `stylua`、Go は `gofmt`、Python は `ruff_organize_imports` → `ruff_format`、`format_on_save` + `lsp_format = "fallback"`）。`stylua` は Mason 管理ではないので手動インストールが必要。

### Go のテスト生成（gotests）

`lua/config/gotests.lua`（`init.lua` から `setup()`）が Go バッファにだけキーマップを張る: `<leader>Gt`（カーソルを囲む関数・メソッド）, `<leader>Ga`（全関数）, `<leader>Ge`（公開関数のみ）。`gotests` は mason-tool-installer が導入する。

### デバッガ（DAP）

`lua/plugins/debug.lua` に nvim-dap + nvim-dap-ui + nvim-dap-go（delve）がある。`delve` は環境ごとに用意する（Mason では導入しない）。基本の使い方は Docker 内の air + dlv への接続（下記の `Attach (docker / podman)`）で、この場合ホスト側の `dlv` は不要。ローカルでのデバッグ（`<leader>dt` など）には PATH 上の `dlv` が必要。キーマップは `<leader>d*`（`db` ブレークポイント, `dc` 開始/続行, `dn`/`di`/`do` ステップ, `dt` Go テストのデバッグ, `du` UI 切替 など）。`<leader>b` は neo-tree 専用のため使わない。
Docker / Podman 内の air + dlv へ接続する構成は `Attach (docker / podman)`（専用アダプタ `go_remote`。ホスト側ポートは不定のため `DAP_REMOTE_PORT` → `docker ps` と `podman ps` の公開ポート選択（`DAP_CONTAINER_CLI` で一方に固定可） → 手入力の順で解決）。コンテナ内のソースパスは環境変数 `DAP_REMOTE_ROOT`（既定 `/app`）で指定し、`substitutePath` でホストのカレントと対応付ける。

### 補完・スニペット

`lua/plugins/cmp.lua` に LuaSnip と blink.cmp がある。blink.cmp は `preset = "none"` で全キーマップを自前定義（Tab/S-Tab で候補選択・スニペット移動、CR で確定）、`snippets.preset = 'luasnip'`。スニペットの読み込み元は 2 系統ある:

- `lua/my_snippets/` — LuaSnip の Lua 形式スニペット（`from_lua` ローダー。現状 `go.lua` の `iferr`。treesitter（go パーサー）で囲んでいる関数の戻り値型を解析して `return` を組み立てる dynamic node を含む）
- `snippets/` — VSCode 形式 JSON（LuaSnip の `from_vscode` ローダーの `lazy_load` で読む。`snippets/package.json` に言語とファイルの対応を書く必要がある。friendly-snippets も同様。プロジェクトの `.vscode/*.code-snippets` は `package.json` が無いため `load_standalone` で読み、言語は各スニペットの `scope` で指定する。blink.cmp は `luasnip` プリセットのため LuaSnip 経由でしかスニペットを読まない）

`lua/plugins/treesitter.lua` は nvim-treesitter の `main` ブランチ API 前提（`require("nvim-treesitter").install` でパーサー導入、`FileType` autocmd で `vim.treesitter.start`）。パーサーのビルドに `tree-sitter-cli` が必要で、`lua/plugins/lsp.lua` の mason-tool-installer が Mason 経由で導入する（初回起動時はインストールが間に合わずパーサーのビルドエラーが出ることがあるので、その場合は nvim を再起動する）。

### VSCode 設定の取り込み（neo-tree）

`lua/config/vscode.lua` が VSCode のユーザー設定（macOS は `~/Library/Application Support/Code/User/settings.json`）とカレントの `.vscode/settings.json`（後者が優先、JSONC 対応）を読み、`lua/plugins/filer.lua` の neo-tree に渡す。`explorer.fileNesting.patterns` は `nesting_rules`（`${capture}` のみ対応、`${basename}` 等は無視）、`files.exclude` の `true` のものは `never_show_by_pattern`（`visible = true` でも隠れる。`when` 付きは非対応）に変換する。読み込みは起動時のカレントディレクトリ基準で、起動後の設定変更は再起動するまで反映されない。

同じ設定は `require("config.vscode").setup_editor()`（`init.lua` から呼ぶ）でエディタ側にも反映する。対象は `files.eol`・`files.encoding`（新規ファイルに適用。既存ファイルは `fileencodings` で UTF-8 → 指定文字コードの順に試す）、`files.insertFinalNewline`/`trimFinalNewlines`/`trimTrailingWhitespace`（`BufWritePre`）、`editor.tabSize`/`indentSize`/`insertSpaces`/`detectIndentation`（`FileType`。detectIndentation は先頭 200 行からの簡易推定）、および `"[go]"` のような言語別上書き。VSCode 側に指定が無い項目は Neovim の設定を変えない。`.editorconfig` は後から適用されるため、あればそちらが優先される。conform.nvim の `format_on_save` とは別に `BufWritePre` が走る点に注意。

### プラグインスペットの構成

`lua/plugins/` は役割別にファイルが分かれている（`filer`=neo-tree, `finder`=telescope, `git`=gitsigns, `tab`=barbar, `status_line`=lualine, `visual`=tokyonight/bongo-cat, `treesitter`, `editor`=hlchunk など）。キーマップは各プラグインのスペック内（`keys` または `config`）で定義されており、集中管理ファイルはない。

### tmux 連携

`lua/plugins/tmux.lua`（vim-tmux-navigator）が `config.options` の `<C-h/j/k/l>` を上書きし、Neovim の分割の端では tmux のペインへ移動する。tmux 側の設定（`~/.tmux.conf`）はリポジトリに含めず、`README.md` の「tmux 連携」に記載している。

## 注意点

- `folke/todo-comments.nvim` の設定は `lua/plugins/coding.lua`（詳細設定＋`]t`/`[t`）にある。
- `lua/config/options.lua` と `lua/config/lazy.lua` の両方で `mapleader` / `maplocalleader` を設定している（Space / `\`）。lazy.nvim 読み込み前に設定されている必要がある。
- `telescope live_grep` と `todo-comments` は ripgrep (`rg`) が必要。
