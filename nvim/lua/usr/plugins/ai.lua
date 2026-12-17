return {
    {
        "zbirenbaum/copilot.lua",
        lazy = true,
        config = function()
            require('copilot').setup({
                panel = { enabled = false },
                suggestion = {
                    enabled = true,
                    auto_trigger = true,
                    hide_during_completion = true,
                    debounce = 75,
                    trigger_on_accept = true,
                    -- shown on the right side of the window instead of ghost text
                    suggestion_notification = require("usr.copilot_preview").on_suggestion,
                    keymap = {
                        accept = "<C-a>",
                        accept_word = "<C-x>",
                        dismiss = "<C-z>",
                        next = "<C-s>",
                        accept_line = false,
                        prev = false
                    },
                },
                filetypes = {
                    yaml = false,
                    markdown = true,
                    help = false,
                    gitcommit = false,
                    gitrebase = false,
                    hgcommit = false,
                    svn = false,
                    cvs = false,
                    ["."] = false,
                },
            })
            require("usr.copilot_preview").setup()
        end
    },
    {
        "supermaven-inc/supermaven-nvim",
        lazy = true,
        config = function()
            require("supermaven-nvim").setup({
                disable_keymaps = false,
                keymaps = {
                    accept_suggestion = "<C-a>",
                    clear_suggestion = "<C-z>",
                    accept_word = "<C-x>",
                },
            })
        end,
    }
}
