-- Neovim の分割と tmux のペインを同じキー（Ctrl + h/j/k/l）で移動する
-- tmux 側の設定（~/.tmux.conf）は README.md の「tmux 連携」を参照
return {
    "christoomey/vim-tmux-navigator",
    init = function()
        -- プラグイン既定のマッピング（<C-\> を含む）は使わず、下の keys で定義する
        vim.g.tmux_navigator_no_mappings = 1
    end,
    cmd = {
        "TmuxNavigateLeft",
        "TmuxNavigateDown",
        "TmuxNavigateUp",
        "TmuxNavigateRight",
    },
    -- config/options.lua の <C-w> 系マッピングを上書きする（tmux の外でも同じように動く）
    keys = {
        { "<C-h>", "<cmd>TmuxNavigateLeft<CR>", desc = "左のウィンドウ / ペインへ" },
        { "<C-j>", "<cmd>TmuxNavigateDown<CR>", desc = "下のウィンドウ / ペインへ" },
        { "<C-k>", "<cmd>TmuxNavigateUp<CR>", desc = "上のウィンドウ / ペインへ" },
        { "<C-l>", "<cmd>TmuxNavigateRight<CR>", desc = "右のウィンドウ / ペインへ" },
    },
}
