return {
    { "nvim-lua/plenary.nvim", lazy = false },
    {
        "eumis/tasks.nvim",
        branch = "dev",
        lazy = true,
        config = function() require("tasks").setup({ sort = "recent" }) end
    },
    {
        "eumis/runb.nvim",
        branch = "dev",
        lazy = true,
        config = function()
            vim.api.nvim_create_autocmd("User", {
                pattern = "RunbEnvChanged",
                callback = function(args)
                    require("usr.statusline").env.set_value(args.data.name)
                end
            })
        end
    },
    {
        "3rd/image.nvim",
        build = false, -- so that it doesn't build the rock https://github.com/3rd/image.nvim/issues/91#issuecomment-2453430239
        opts = {
            processor = "magick_cli",
        }
    }
}
