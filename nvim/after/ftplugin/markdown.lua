vim.keymap.set("n", 'tt', function() require("usr.markdown").add_task() end)
vim.keymap.set("n", 't<space>', function() require("usr.markdown").set_task(' ') end)
vim.keymap.set("n", 't/', function() require("usr.markdown").set_task('/') end)
vim.keymap.set("n", 'tx', function() require("usr.markdown").set_task('x') end)
vim.keymap.set("n", 't-', function() require("usr.markdown").set_task('-') end)
vim.keymap.set("n", 't?', function() require("usr.markdown").set_task('?') end)
vim.keymap.set("n", 't?', function() require("usr.markdown").set_task('?') end)

vim.keymap.set("i", "<C-CR>", function() require("usr.markdown").set_task('?') end)
