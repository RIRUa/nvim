-- ------------------------------------
-- Treesitter
-- ------------------------------------
-- main ブランチ API 前提。パーサーのインストールには tree-sitter-cli が必要
-- （plugins/lsp.lua の mason-tool-installer で導入）。
local parsers = { "go", "gomod", "gosum", "lua", "vim", "vimdoc", "query", "markdown", "markdown_inline",
    -- Vue（vue パーサーは template/script/style 内の言語を injection で使うため html/css/js/ts も必要）
    "vue", "html", "css", "javascript", "typescript",
    -- Next.js（React）: .tsx / .jsx 用の tsx パーサーと設定ファイル用の json
    "tsx", "json" }

return {
    {
        "nvim-treesitter/nvim-treesitter",
        branch = "main",
        build = ":TSUpdate",
        lazy = false,
        -- mason が PATH に bin を追加してから install() を呼ぶため（tree-sitter-cli を使う）
        dependencies = { "mason-org/mason.nvim" },
        config = function()
            local ts = require("nvim-treesitter")
            ts.setup()
            ts.install(parsers) -- インストール済みなら何もしない（非同期）

            -- main ブランチではハイライトを自前で開始する必要がある
            vim.api.nvim_create_autocmd("FileType", {
                group = vim.api.nvim_create_augroup("my.treesitter", {}),
                pattern = { "go", "gomod", "gosum", "lua", "vim", "help", "query", "markdown",
                    "vue", "html", "css", "javascript", "typescript",
                    "javascriptreact", "typescriptreact", "json" },
                callback = function(args)
                    pcall(vim.treesitter.start, args.buf)
                end,
            })
        end,
    },
}
