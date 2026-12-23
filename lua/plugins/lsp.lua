-- ------------------------------------
-- LSP
-- ------------------------------------
---@type LazySpec
return {
    {
        "neovim/nvim-lspconfig",
        dependencies = {
            -- Luaのためにmasonを導入（config = true で自動初期化）
            -- PATH は append にして、mise 管理の gopls / go を Mason の bin より優先させる
            { "mason-org/mason.nvim",           opts = { PATH = "append" } },
            { "mason-org/mason-lspconfig.nvim" },
            "saghen/blink.cmp", -- capabilities の取得に使う
        },
        config = function()
            -- 1. Mason で管理したい LSP を自動インストール対象にする
            require("mason-lspconfig").setup({
                -- gopls は mise で管理するため含めない
                -- Vue は vue_ls（Volar）+ ts_ls（TypeScript プラグイン経由）のハイブリッド構成
                -- eslint: プロジェクトの ESLint 設定で診断 / tailwindcss: クラス名補完（Next.js 向け）
                -- Python: basedpyright（型チェック・補完）+ ruff（lint / フォーマット）
                ensure_installed = { "lua_ls", "vue_ls", "ts_ls", "eslint", "tailwindcss", "basedpyright", "ruff" },
            })

            -- 2. require('lspconfig').xxx.setup() は使わず、
            -- Neovim 0.11標準の vim.lsp.config() で設定データを登録する
            -- 全サーバー共通: blink.cmp が対応する補完機能を伝える
            vim.lsp.config("*", {
                capabilities = require("blink.cmp").get_lsp_capabilities(),
            })

            vim.lsp.config("lua_ls", {
                settings = {
                    Lua = {
                        diagnostics = {
                            -- Neovimの global型（vimなど）を認識させて警告を消す
                            globals = { "vim" },
                        },
                    },
                },
            })

            -- Python (uv): uv は仮想環境をプロジェクト直下の .venv に作る。
            -- ルートは uv.lock / pyproject.toml で判定し、.venv の python を basedpyright に教える
            local python_root_markers = { "uv.lock", "pyproject.toml", "pyrightconfig.json", ".git" }
            vim.lsp.config("basedpyright", {
                root_markers = python_root_markers,
                before_init = function(_, config)
                    local root = config.root_dir
                    if not root then
                        return
                    end
                    local python = root .. "/.venv/bin/python"
                    if vim.fn.executable(python) == 1 then
                        config.settings = vim.tbl_deep_extend("force", config.settings or {}, {
                            python = { pythonPath = python },
                        })
                    end
                end,
                settings = {
                    basedpyright = {
                        -- import の整理は ruff に任せる
                        disableOrganizeImports = true,
                        analysis = {
                            typeCheckingMode = "standard",
                            autoSearchPaths = true,
                            useLibraryCodeForTypes = true,
                        },
                    },
                },
            })

            -- ruff は lint / フォーマット専用。hover は basedpyright と重複するので無効化する
            vim.lsp.config("ruff", {
                root_markers = python_root_markers,
                on_attach = function(client)
                    client.server_capabilities.hoverProvider = false
                end,
            })

            -- Vue: vue_ls は template/style を担当し、<script> の TS は ts_ls に任せる。
            -- ts_ls に @vue/typescript-plugin を読み込ませて .vue 内の型情報を扱えるようにする
            local vue_plugin = {
                name = "@vue/typescript-plugin",
                location = vim.fn.stdpath("data")
                    .. "/mason/packages/vue-language-server/node_modules/@vue/language-server",
                languages = { "vue" },
                configNamespace = "typescript",
            }
            vim.lsp.config("ts_ls", {
                init_options = { plugins = { vue_plugin } },
                filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact", "vue" },
            })
        end,
    },
    {
        -- LSP 以外の Mason パッケージ（mason-lspconfig の ensure_installed は LSP 専用）
        "WhoIsSethDaniel/mason-tool-installer.nvim",
        dependencies = { "mason-org/mason.nvim" },
        opts = {
            ensure_installed = {
                "tree-sitter-cli", -- nvim-treesitter (main) のパーサービルドに必要
                "prettier", -- conform.nvim の Vue / JS / TS 等のフォーマッタ
                "gotests", -- Go のテスト雛形生成（config/gotests.lua）
                -- delve は環境ごとに用意するため含めない（plugins/debug.lua を参照）
            },
        },
    },
    {
        -- Neovim の Lua API（vim.*）の補完・型情報を lua_ls に与える
        "folke/lazydev.nvim",
        ft = "lua",
        opts = {},
    },
}
