-- --------------------
-- VSCode の設定ファイルを neo-tree 用の設定に変換する
--   - explorer.fileNesting.patterns -> neo-tree の nesting_rules
--   - files.exclude                 -> neo-tree の never_show_by_pattern（glob のまま渡す）
--   - files.* / editor.* / "[言語]"  -> 改行・文字コード・インデント・保存時の整形（setup_editor）
-- 読み込み元: ユーザー設定 → カレントの .vscode/settings.json（後者が優先）
-- --------------------
local M = {}

-- JSONC（コメント・末尾カンマ付き JSON）を素の JSON に変換する
local function strip_jsonc(text)
    -- 1 パス目: コメントを除去（文字列内の // や /* は対象外）
    local out, i, n, in_str = {}, 1, #text, false
    while i <= n do
        local c = text:sub(i, i)
        if in_str then
            out[#out + 1] = c
            if c == "\\" then
                out[#out + 1] = text:sub(i + 1, i + 1)
                i = i + 1
            elseif c == '"' then
                in_str = false
            end
        else
            local two = text:sub(i, i + 1)
            if c == '"' then
                in_str = true
                out[#out + 1] = c
            elseif two == "//" then
                local nl = text:find("\n", i, true)
                i = (nl or n + 1) - 1
            elseif two == "/*" then
                local _, e = text:find("*/", i + 2, true)
                i = e or n
            else
                out[#out + 1] = c
            end
        end
        i = i + 1
    end
    text = table.concat(out)

    -- 2 パス目: } や ] の直前にある末尾カンマを除去
    out, i, n, in_str = {}, 1, #text, false
    while i <= n do
        local c = text:sub(i, i)
        if in_str then
            out[#out + 1] = c
            if c == "\\" then
                out[#out + 1] = text:sub(i + 1, i + 1)
                i = i + 1
            elseif c == '"' then
                in_str = false
            end
        elseif c == '"' then
            in_str = true
            out[#out + 1] = c
        elseif c == "," then
            local nxt = text:match("^%s*([%]}])", i + 1)
            if not nxt then
                out[#out + 1] = c
            end
        else
            out[#out + 1] = c
        end
        i = i + 1
    end
    return table.concat(out)
end

local function read_settings(path)
    local f = io.open(path, "r")
    if not f then
        return {}
    end
    local text = f:read("*a")
    f:close()
    local ok, decoded = pcall(vim.json.decode, strip_jsonc(text))
    if not ok or type(decoded) ~= "table" then
        vim.schedule(function()
            vim.notify("VSCode 設定の読み込みに失敗: " .. path, vim.log.levels.WARN)
        end)
        return {}
    end
    return decoded
end

local function user_settings_path()
    local sysname = vim.uv.os_uname().sysname
    if sysname == "Darwin" then
        return vim.fs.joinpath(vim.env.HOME, "Library/Application Support/Code/User/settings.json")
    elseif sysname == "Windows_NT" then
        return vim.fs.joinpath(vim.env.APPDATA or "", "Code/User/settings.json")
    end
    return vim.fs.joinpath(vim.env.HOME, ".config/Code/User/settings.json")
end

-- Lua パターンのメタ文字をエスケープする
local function escape_lua(s)
    return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

-- ---------- ネスト ----------

-- VSCode のネストパターン 1 件を neo-tree の rule に変換する（変換できなければ nil）
--   key:   "*.ts" や "package.json"（最初の * がキャプチャ）
--   value: "${capture}.js, ${capture}.d.ts"
local function convert_nesting(key, value)
    if type(key) ~= "string" or type(value) ~= "string" then
        return nil
    end
    key = key:gsub("^%*%*/", "")

    local pattern
    local star = key:find("*", 1, true)
    if star then
        -- 最初の * だけキャプチャ、以降の * は任意の文字列
        local head, tail = key:sub(1, star - 1), key:sub(star + 1)
        pattern = "^" .. escape_lua(head) .. "(.+)" .. escape_lua(tail):gsub("%%%*", ".*") .. "$"
    else
        pattern = "^" .. escape_lua(key) .. "$"
    end
    -- キーに * が無い場合の ${capture} はファイル名全体（%0）として扱う
    local capture = star and "%1" or "%0"

    local files = {}
    for part in value:gmatch("[^,]+") do
        part = vim.trim(part)
        -- ${basename} などの未対応変数を含むものは変換しない
        local has_unsupported = part:gsub("%${capture}", ""):find("%${", 1)
        if part ~= "" and not has_unsupported then
            -- 置換文字列として使うので、リテラルの % は先にエスケープする
            part = part:gsub("%%", "%%%%"):gsub("%${capture}", function()
                return capture
            end)
            files[#files + 1] = part
        end
    end
    if #files == 0 then
        return nil
    end
    return { pattern = pattern, files = files }
end

-- ---------- 除外 ----------

-- {a,b} を展開する（1 階層のみ）
local function expand_braces(glob)
    local pre, body, post = glob:match("^(.-){([^{}]*)}(.*)$")
    if not pre then
        return { glob }
    end
    local result = {}
    for alt in (body .. ","):gmatch("([^,]*),") do
        vim.list_extend(result, expand_braces(pre .. alt .. post))
    end
    return result
end

-- files.exclude の glob を neo-tree の glob に正規化する。
-- neo-tree は "/" を含むものはフルパス、含まないものはファイル名に対して照合し、
-- glob 自体は neo-tree 側で Lua パターンに変換される（* は / も跨ぐ）。
local function normalize_glob(glob)
    glob = glob:gsub("^%*%*/", "") -- 先頭の **/ は不要（名前照合になる）
    glob = glob:gsub("%*%*", "*")
    if glob:find("/", 1, true) then
        glob = "*/" .. glob -- フルパスの途中から一致させる
    end
    return glob
end

-- ---------- エントリポイント ----------

-- ユーザー設定 → .vscode/settings.json の順に読み、マージした結果を返す（初回のみ読み込み）。
-- オブジェクト型の設定（files.exclude や "[go]" など）はスコープ間でキー単位にマージされる。
local cache
function M.settings()
    if cache then
        return cache
    end
    cache = {}
    for _, path in ipairs({
        user_settings_path(),
        vim.fs.joinpath(vim.fn.getcwd(), ".vscode", "settings.json"),
    }) do
        for k, v in pairs(read_settings(path)) do
            if type(v) == "table" and type(cache[k]) == "table" and not vim.islist(v) then
                cache[k] = vim.tbl_extend("force", cache[k], v)
            else
                cache[k] = v
            end
        end
    end
    return cache
end

---@return { nesting_rules: table, never_show_by_pattern: string[] }
function M.load()
    local settings = M.settings()
    local nesting = settings["explorer.fileNesting.patterns"] or {}
    local exclude = settings["files.exclude"] or {}
    local nesting_enabled = settings["explorer.fileNesting.enabled"] ~= false

    local nesting_rules = {}
    if nesting_enabled then
        for key, value in pairs(nesting) do
            local rule = convert_nesting(key, value)
            if rule then
                nesting_rules["vscode:" .. key] = rule
            end
        end
    end

    local never_show = {}
    for glob, enabled in pairs(exclude) do
        -- { when = ... } 形式の条件付き除外は未対応（true のものだけ使う）
        if enabled == true then
            for _, g in ipairs(expand_braces(glob)) do
                never_show[#never_show + 1] = normalize_glob(g)
            end
        end
    end
    table.sort(never_show)

    return { nesting_rules = nesting_rules, never_show_by_pattern = never_show }
end

-- ---------- エディタ設定（改行・インデント・保存時の整形） ----------

-- 対象とする設定キー（"[言語]" ごとの上書きも同じキーだけ見る）
local EDITOR_KEYS = {
    "files.eol",
    "files.encoding",
    "files.insertFinalNewline",
    "files.trimFinalNewlines",
    "files.trimTrailingWhitespace",
    "editor.tabSize",
    "editor.indentSize",
    "editor.insertSpaces",
    "editor.detectIndentation",
}

-- VSCode の言語 ID → Neovim の filetype（違うものだけ）
local LANG_TO_FT = {
    shellscript = "sh",
    plaintext = "text",
    csharp = "cs",
    makefile = "make",
    jsonc = "jsonc",
    dockerfile = "dockerfile",
}

-- VSCode の files.encoding → Neovim の fileencoding
local ENCODINGS = {
    utf8 = "utf-8",
    utf8bom = "utf-8",
    utf16le = "utf-16le",
    utf16be = "utf-16",
    shiftjis = "sjis",
    eucjp = "euc-jp",
    iso88591 = "latin1",
    windows1252 = "cp1252",
    gbk = "cp936",
    big5 = "big5",
    euckr = "euc-kr",
}

-- filetype に対する実効設定（言語別の "[lang]" 設定が全体設定を上書きする）
local function effective(ft)
    local settings = M.settings()
    local eff = {}
    for _, k in ipairs(EDITOR_KEYS) do
        eff[k] = settings[k]
    end
    for key, over in pairs(settings) do
        if type(over) == "table" and key:match("^%[.+%]$") then
            for lang in key:gmatch("%[([^%]]+)%]") do
                if (LANG_TO_FT[lang] or lang) == ft then
                    for _, k in ipairs(EDITOR_KEYS) do
                        if over[k] ~= nil then
                            eff[k] = over[k]
                        end
                    end
                end
            end
        end
    end
    return eff
end

-- 既存ファイルの先頭 200 行からインデントを推定する（editor.detectIndentation 相当の簡易版）
---@return { expandtab: boolean, width: integer? }?
local function detect_indent(buf)
    local tabs, spaces, diffs, prev = 0, 0, {}, 0
    for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, 200, false)) do
        if line:match("^\t") then
            tabs = tabs + 1
        elseif line:match("^ +%S") then
            spaces = spaces + 1
            local w = #line:match("^ +")
            local d = math.abs(w - prev)
            if d >= 2 and d <= 8 then
                diffs[d] = (diffs[d] or 0) + 1
            end
            prev = w
        end
    end
    if tabs == 0 and spaces == 0 then
        return nil
    end
    if tabs > spaces then
        return { expandtab = false }
    end
    local best, best_n = nil, 0
    for d = 2, 8 do
        if (diffs[d] or 0) > best_n then
            best, best_n = d, diffs[d]
        end
    end
    return { expandtab = true, width = best }
end

-- インデント関連のオプションをバッファに反映する
local function apply_indent(buf, eff)
    local tab_size, size, spaces = eff["editor.tabSize"], eff["editor.indentSize"], eff["editor.insertSpaces"]
    if tab_size == nil and size == nil and spaces == nil then
        return -- VSCode 側に指定が無ければ Neovim 側の設定を変えない
    end
    local bo = vim.bo[buf]
    local ts = type(tab_size) == "number" and tab_size or bo.tabstop
    local sw = type(size) == "number" and size or ts
    local expand = bo.expandtab
    if type(spaces) == "boolean" then
        expand = spaces
    end

    -- 既存ファイルは内容から推定した値を優先する（detectIndentation の既定は true）
    if eff["editor.detectIndentation"] ~= false then
        local detected = detect_indent(buf)
        if detected then
            expand = detected.expandtab
            if detected.width then
                ts, sw = detected.width, detected.width
            end
        end
    end

    bo.tabstop, bo.shiftwidth, bo.softtabstop, bo.expandtab = ts, sw, sw, expand
end

-- 末尾の空行を削除する
local function trim_final_newlines(buf)
    local count = vim.api.nvim_buf_line_count(buf)
    local last = count
    while last > 1 and vim.api.nvim_buf_get_lines(buf, last - 1, last, false)[1] == "" do
        last = last - 1
    end
    if last < count then
        vim.api.nvim_buf_set_lines(buf, last, count, false, {})
    end
end

-- 行末の空白を削除する（カーソル位置・検索履歴・ジャンプリストは保持）
local function trim_trailing_whitespace(buf)
    vim.api.nvim_buf_call(buf, function()
        local view = vim.fn.winsaveview()
        vim.cmd([[keeppatterns keepjumps silent! %s/\s\+$//e]])
        vim.fn.winrestview(view)
    end)
end

-- 新規ファイルに files.eol / files.encoding を反映する
local function apply_new_file(buf)
    local ft = vim.bo[buf].filetype
    if ft == "" then
        ft = vim.filetype.match({ buf = buf, filename = vim.api.nvim_buf_get_name(buf) }) or ""
    end
    local eff = effective(ft)

    local eol = eff["files.eol"]
    if eol == "\n" then
        vim.bo[buf].fileformat = "unix"
    elseif eol == "\r\n" then
        vim.bo[buf].fileformat = "dos"
    end -- "auto" などは OS の既定に任せる

    local enc = eff["files.encoding"]
    if ENCODINGS[enc] then
        vim.bo[buf].fileencoding = ENCODINGS[enc]
        vim.bo[buf].bomb = enc == "utf8bom"
    end
end

-- VSCode のエディタ設定を Neovim に反映する（起動時に 1 度だけ呼ぶ）
function M.setup_editor()
    local settings = M.settings()

    -- 既存ファイルの文字コード: 先に UTF-8 として試し、だめなら指定の文字コードで開く
    local enc = ENCODINGS[settings["files.encoding"]]
    if enc and enc ~= "utf-8" then
        vim.opt.fileencodings = { "ucs-bom", "utf-8", enc, "default", "latin1" }
    end

    local group = vim.api.nvim_create_augroup("VscodeEditorSettings", { clear = true })

    -- インデント: 言語別設定を反映するため FileType で適用する
    -- （.editorconfig は後から適用されるので、あればそちらが優先される）
    vim.api.nvim_create_autocmd("FileType", {
        group = group,
        callback = function(args)
            if vim.bo[args.buf].buftype == "" then
                apply_indent(args.buf, effective(args.match))
            end
        end,
    })

    vim.api.nvim_create_autocmd("BufNewFile", {
        group = group,
        callback = function(args)
            apply_new_file(args.buf)
        end,
    })

    -- 保存時の整形（trailing whitespace → 末尾の空行 → 最終改行の順）
    vim.api.nvim_create_autocmd("BufWritePre", {
        group = group,
        callback = function(args)
            local buf = args.buf
            if vim.bo[buf].buftype ~= "" or not vim.bo[buf].modifiable then
                return
            end
            local eff = effective(vim.bo[buf].filetype)
            if eff["files.trimTrailingWhitespace"] == true then
                trim_trailing_whitespace(buf)
            end
            if eff["files.trimFinalNewlines"] == true then
                trim_final_newlines(buf)
            end
            local final = eff["files.insertFinalNewline"]
            if final == true then
                vim.bo[buf].fixeol, vim.bo[buf].endofline = true, true
            elseif final == false then
                vim.bo[buf].fixeol = false -- 最終改行が無いファイルをそのまま保つ
            end
        end,
    })
end

return M
