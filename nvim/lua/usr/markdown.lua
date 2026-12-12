local M = {}

---Replace the checkbox state of the task on the current line
---@param char string
M.set_task = function(char)
    local line = vim.api.nvim_get_current_line()
    line = line:gsub('- *%[.%]', '- [' .. char .. ']')
    vim.api.nvim_set_current_line(line)
end

---Turn the list item on the current line into a task
M.add_task = function()
    vim.api.nvim_input('0f-a [ ]<esc>')
end

M.new_row = function()
end

return M
