-- ------------------------------------
-- デバッガ（DAP）: Go は delve
-- ------------------------------------
-- キーマップは <leader>d* に集約（<leader>b は neo-tree と衝突するため使わない）
---@type LazySpec
return {
    {
        "mfussenegger/nvim-dap",
        dependencies = {
            "rcarriga/nvim-dap-ui",
            "nvim-neotest/nvim-nio", -- nvim-dap-ui の依存
            "leoluz/nvim-dap-go", -- delve のアダプタ・Go 用の構成を提供
        },
        keys = {
            { "<leader>db", function() require("dap").toggle_breakpoint() end, desc = "Debug: ブレークポイント切替" },
            { "<leader>dB", function() require("dap").set_breakpoint(vim.fn.input("Condition: ")) end, desc = "Debug: 条件付きブレークポイント" },
            { "<leader>dc", function() require("dap").continue() end, desc = "Debug: 開始 / 続行" },
            { "<leader>dn", function() require("dap").step_over() end, desc = "Debug: ステップオーバー" },
            { "<leader>di", function() require("dap").step_into() end, desc = "Debug: ステップイン" },
            { "<leader>do", function() require("dap").step_out() end, desc = "Debug: ステップアウト" },
            { "<leader>dr", function() require("dap").run_last() end, desc = "Debug: 直前の構成を再実行" },
            { "<leader>dx", function() require("dap").terminate() end, desc = "Debug: 終了" },
            { "<leader>dt", function() require("dap-go").debug_test() end, desc = "Debug: カーソル位置の Go テスト" },
            { "<leader>dT", function() require("dap-go").debug_last_test() end, desc = "Debug: 直前の Go テストを再実行" },
            { "<leader>du", function() require("dapui").toggle() end, desc = "Debug: UI 切替" },
            { "<leader>de", function() require("dapui").eval() end, mode = { "n", "v" }, desc = "Debug: 式を評価" },
        },
        config = function()
            local dap, dapui = require("dap"), require("dapui")

            -- delve（dlv）は Mason が導入し、PATH 経由で見つける
            require("dap-go").setup()
            dapui.setup()

            -- Docker 内の air + dlv（headless :2345）へ接続する構成
            -- コンテナ内のソースの場所は環境変数 DAP_REMOTE_ROOT で変更できる（既定 /app）
            -- substitutePath がズレるとブレークポイントが止まらない
            table.insert(dap.configurations.go, {
                type = "go",
                name = "Attach (docker :2345)",
                mode = "remote",
                request = "attach",
                host = "127.0.0.1",
                port = 2345,
                substitutePath = {
                    { from = vim.fn.getcwd(), to = vim.env.DAP_REMOTE_ROOT or "/app" },
                },
            })

            -- デバッグ開始 / 終了に合わせて UI を自動で開閉する
            dap.listeners.after.event_initialized["dapui_config"] = function()
                dapui.open()
            end
            dap.listeners.before.event_terminated["dapui_config"] = function()
                dapui.close()
            end
            dap.listeners.before.event_exited["dapui_config"] = function()
                dapui.close()
            end

            vim.fn.sign_define("DapBreakpoint", { text = "●", texthl = "DiagnosticError" })
            vim.fn.sign_define("DapStopped", { text = "▶", texthl = "DiagnosticOk", linehl = "Visual" })
        end,
    },
}
