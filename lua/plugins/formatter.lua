-- ------------------------------------
-- フォーマッタ
-- ------------------------------------
return {
    {
        "stevearc/conform.nvim",
        opts = {
            formatters_by_ft = {
                lua = { "stylua" },
                go = { "gofmt" },
                -- Python: import 整理 → フォーマット（ruff は Mason 版を使用）
                python = { "ruff_organize_imports", "ruff_format" },
                -- Prettier（プロジェクトの node_modules/.bin を優先し、無ければ Mason 版を使う）
                vue = { "prettier" },
                javascript = { "prettier" },
                javascriptreact = { "prettier" },
                typescript = { "prettier" },
                typescriptreact = { "prettier" },
                css = { "prettier" },
                html = { "prettier" },
                json = { "prettier" },
            },

            format_on_save = {
                timeout_ms = 3000, -- Prettier は起動が遅いため長めにする
                lsp_format = "fallback",
            },
        },
    },
}
