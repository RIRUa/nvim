-- ========================================
-- config.gotests
-- gotests でテーブル駆動テストの雛形を生成する（Go バッファ専用キーマップ）
-- ========================================
local M = {}

local function notify(msg, level)
    vim.notify("gotests: " .. msg, level or vim.log.levels.INFO)
end

-- 先頭を大文字にする（gotests の FullName に合わせる）
local function title(text)
    return (text:gsub("^%l", string.upper))
end

-- カーソルを囲む関数・メソッドに一致する -only 用の正規表現を返す
local function pattern_at_cursor()
    local ok, parser = pcall(vim.treesitter.get_parser, 0, "go")
    if not ok or not parser then
        return nil
    end
    parser:parse()

    local row, col = unpack(vim.api.nvim_win_get_cursor(0))
    local node = vim.treesitter.get_node({ pos = { row - 1, col } })
    while node and node:type() ~= "function_declaration" and node:type() ~= "method_declaration" do
        node = node:parent()
    end
    if not node then
        return nil
    end

    local name = vim.treesitter.get_node_text(node:field("name")[1], 0)
    local receiver = node:field("receiver")[1]
    if not receiver then
        return "^" .. name .. "$"
    end

    -- メソッドは「レシーバ型名 + メソッド名」で指定し、別の型の同名メソッドを除く
    -- "(s *Stack[T])" -> "Stack"
    local type_node = receiver:named_child(0):field("type")[1]
    local type_name = vim.treesitter.get_node_text(type_node, 0):match("[^%*%(%)%[%s]+")
    -- ジェネリクスの型引数は FullName に含まれるため、あってもなくても一致させる
    return "^" .. title(type_name) .. [[(\[.*\])?]] .. title(name) .. "$"
end

-- テストファイルを開き、指定のテスト関数へ移動する
local function open_test(path, test_name)
    local win = vim.fn.bufwinid(vim.fn.bufnr("^" .. path .. "$"))
    if win ~= -1 then
        vim.api.nvim_set_current_win(win)
        vim.cmd.checktime()
    else
        vim.cmd.vsplit(vim.fn.fnameescape(path))
        vim.cmd.checktime()
    end
    if test_name then
        vim.fn.search([[^func ]] .. test_name .. [[\>]], "w")
    end
end

-- gotests を実行する。selector は { "-all" } などの対象指定フラグ
local function generate(selector)
    if vim.fn.executable("gotests") == 0 then
        notify("コマンドが見つかりません（:MasonInstall gotests）", vim.log.levels.ERROR)
        return
    end

    local source = vim.api.nvim_buf_get_name(0)
    if source == "" or source:match("_test%.go$") then
        notify("テスト対象の .go ファイルで実行してください", vim.log.levels.WARN)
        return
    end

    local test_path = source:gsub("%.go$", "_test.go")
    local test_buf = vim.fn.bufnr("^" .. test_path .. "$")
    if test_buf ~= -1 and vim.bo[test_buf].modified then
        notify("テストファイルに未保存の変更があります", vim.log.levels.WARN)
        return
    end

    -- gotests はディスク上の内容を読むので先に保存する
    vim.cmd.update()

    local cmd = vim.list_extend({ "gotests", "-w" }, selector)
    table.insert(cmd, source)

    vim.system(cmd, { text = true }, vim.schedule_wrap(function(result)
        local output = vim.trim((result.stdout or "") .. (result.stderr or ""))
        if result.code ~= 0 then
            notify(output, vim.log.levels.ERROR)
            return
        end

        local test_name = output:match("Generated (%S+)")
        if not test_name then
            -- 生成済み・対象なしの場合は gotests のメッセージをそのまま出す
            notify(output, vim.log.levels.WARN)
            return
        end
        notify(output)
        open_test(test_path, test_name)
    end))
end

function M.function_at_cursor()
    local pattern = pattern_at_cursor()
    if not pattern then
        notify("カーソルを関数の中に置いてください", vim.log.levels.WARN)
        return
    end
    generate({ "-only", pattern })
end

function M.all()
    generate({ "-all" })
end

function M.exported()
    generate({ "-exported" })
end

function M.setup()
    vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("my.gotests", { clear = true }),
        pattern = "go",
        callback = function(args)
            local function map(lhs, rhs, desc)
                vim.keymap.set("n", lhs, rhs, { buffer = args.buf, desc = desc })
            end
            map("<leader>Gt", M.function_at_cursor, "gotests: カーソル位置の関数")
            map("<leader>Ga", M.all, "gotests: ファイル内の全関数")
            map("<leader>Ge", M.exported, "gotests: 公開関数のみ")
        end,
    })
end

return M
