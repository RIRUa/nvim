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
            "leoluz/nvim-dap-go",    -- delve のアダプタ・Go 用の構成を提供
        },
        keys = {
            { "<leader>db", function() require("dap").toggle_breakpoint() end, desc = "Debug: ブレークポイント切替" },
            { "<leader>dB", function() require("dap").set_breakpoint(vim.fn.input("Condition: ")) end, desc = "Debug: 条件付きブレークポイント" },
            { "<leader>dc", function() require("dap").continue() end, desc = "Debug: 開始 / 続行" },
            { "<leader>dn", function() require("dap").step_over() end, desc = "Debug: ステップオーバー" },
            { "<leader>di", function() require("dap").step_into() end, desc = "Debug: ステップイン" },
            { "<leader>do", function() require("dap").step_out() end, desc = "Debug: ステップアウト" },
            { "<leader>dr", function() require("dap").run_last() end, desc = "Debug: 直前の構成を再実行" },
            -- attach（コンテナの dlv へ接続）では切断だけにする。terminate() は dlv とサーバーごと
            -- 終了させるため、同じ操作で再接続できなくなる
            { "<leader>dx", function()
                local dap = require("dap")
                local session = dap.session()
                if session and session.config.request == "attach" then
                    dap.disconnect({ terminateDebuggee = false })
                    require("dapui").close()
                else
                    dap.terminate()
                end
            end, desc = "Debug: 終了" },
            { "<leader>dt", function() require("dap-go").debug_test() end, desc = "Debug: カーソル位置の Go テスト" },
            { "<leader>dT", function() require("dap-go").debug_last_test() end, desc = "Debug: 直前の Go テストを再実行" },
            { "<leader>du", function() require("dapui").toggle() end, desc = "Debug: UI 切替" },
            { "<leader>de", function() require("dapui").eval() end, mode = { "n", "v" }, desc = "Debug: 式を評価" },
        },
        config = function()
            local dap, dapui = require("dap"), require("dapui")

            -- delve（dlv）は環境ごとに用意する（Mason では導入しない）
            -- 基本は Docker 内の air + dlv に接続して使うため、その場合ホスト側の dlv は不要。
            -- ローカルでのデバッグ（<leader>dt など）には PATH 上の dlv が必要
            require("dap-go").setup()
            dapui.setup()

            -- Docker 内の air + dlv（headless）へ接続する構成
            -- dap-go の "go" アダプタは port 指定時にローカルで dlv を起動してしまうため、
            -- 接続だけ行う専用アダプタ "go_remote" を使う
            dap.adapters.go_remote = function(callback, config)
                callback({ type = "server", host = config.host or "127.0.0.1", port = config.port })
            end

            -- ホスト側の公開ポートを決める（コンテナのポートが不定のため実行時に解決）
            -- 1. 環境変数 DAP_REMOTE_PORT  2. docker / podman ps の公開ポート一覧から選択  3. 手入力
            -- 使うコンテナランタイムは環境変数 DAP_CONTAINER_CLI（docker / podman）で固定できる。
            -- 未指定なら PATH 上にある docker と podman の両方を調べる
            local function container_clis()
                local cli = vim.env.DAP_CONTAINER_CLI
                if cli and cli ~= "" then
                    return { cli }
                end
                local list = {}
                for _, c in ipairs({ "docker", "podman" }) do
                    if vim.fn.executable(c) == 1 then
                        table.insert(list, c)
                    end
                end
                return list
            end

            local function resolve_port()
                local env = tonumber(vim.env.DAP_REMOTE_PORT)
                if env then
                    return env
                end

                local ports = {}
                local clis = container_clis()
                for _, cli in ipairs(clis) do
                    local out = vim.fn.systemlist({ cli, "ps", "--format", "{{.Names}}\t{{.Ports}}" })
                    if vim.v.shell_error == 0 then
                        for _, line in ipairs(out) do
                            local name, mapping = line:match("^(.-)\t(.*)$")
                            -- 例: 0.0.0.0:49153->2345/tcp  → ホスト側 49153
                            for host_port, cport in (mapping or ""):gmatch(":(%d+)%->(%d+)/tcp") do
                                local label = ("%s  :%s -> %s"):format(name, host_port, cport)
                                -- 複数ランタイムがある場合のみ接頭辞で区別する
                                if #clis > 1 then
                                    label = ("[%s] %s"):format(cli, label)
                                end
                                table.insert(ports, { port = tonumber(host_port), label = label })
                            end
                        end
                    end
                end

                if #ports == 1 then
                    return ports[1].port
                elseif #ports > 1 then
                    -- nvim-dap の設定関数は coroutine 内で呼ばれるので、選択結果を yield で受け取る
                    local co = coroutine.running()
                    vim.ui.select(ports, {
                        prompt = "接続するコンテナ:",
                        format_item = function(item) return item.label end,
                    }, function(choice)
                        -- 標準の vim.ui.select はコールバックを同期で呼ぶ。yield より前に
                        -- resume すると失敗して固まるので、次のループに回す
                        vim.schedule(function()
                            coroutine.resume(co, choice and choice.port)
                        end)
                    end)
                    return coroutine.yield()
                end
                return tonumber(vim.fn.input("dlv のホスト側ポート: "))
            end

            -- コンテナ内のソースの場所は環境変数 DAP_REMOTE_ROOT で変更できる（既定 /app）
            -- substitutePath がズレるとブレークポイントが止まらない
            table.insert(dap.configurations.go, {
                type = "go_remote",
                name = "Attach (docker / podman)",
                mode = "remote",
                request = "attach",
                host = "127.0.0.1",
                port = resolve_port,
                substitutePath = function()
                    return { { from = vim.fn.getcwd(), to = vim.env.DAP_REMOTE_ROOT or "/app" } }
                end,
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

