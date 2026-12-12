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

---Split a table row on unescaped pipes
---@param line string
---@return string[] segments text before the first pipe, between pipes and after the last pipe
---@return integer[] starts 0-based byte offset of each segment in line
local function split_row(line)
    local segments, starts = {}, { 0 }
    local start = 1
    local i = 1
    while i <= #line do
        local c = line:sub(i, i)
        if c == '\\' then
            i = i + 2
        else
            if c == '|' then
                table.insert(segments, line:sub(start, i - 1))
                table.insert(starts, i)
                start = i + 1
            end
            i = i + 1
        end
    end
    table.insert(segments, line:sub(start))
    return segments, starts
end

---Check with the markdown treesitter parser whether a line belongs to a pipe table
---@param row integer 1-based line number
---@param line string
---@return boolean
local function in_table(row, line)
    -- look up the node at the first non-blank character: in insert mode the cursor
    -- can be at the end of the line, where no row node is found
    local first = line:find('%S')
    if not first then
        return false
    end
    local parser = vim.treesitter.get_parser(0, 'markdown', { error = false })
    if not parser then
        return false
    end
    parser:parse({ row - 1, row }) -- incremental, root tree only
    local node = parser:named_node_for_range({ row - 1, first - 1, row - 1, first - 1 })
    while node do
        if node:type() == 'pipe_table' then
            return true
        end
        node = node:parent()
    end
    return false
end

---Insert a table row below the current line and move the cursor into it.
---With col, text after col in its cell moves to the same cell of the new row.
---@param col integer? 0-based byte column whose cell the cursor goes to; nil for the first cell
---@return boolean inserted false when the current line is not a table row
local function insert_row(col)
    local row = vim.api.nvim_win_get_cursor(0)[1]
    local line = vim.api.nvim_get_current_line()
    local segments, starts = split_row(line)

    -- text before the first pipe and after the last one is a cell only when it is not blank
    local first = segments[1]:match('^%s*$') and 2 or 1
    local last = segments[#segments]:match('^%s*$') and #segments - 1 or #segments
    if #segments < 2 or first > last or not in_table(row, line) then
        return false
    end

    -- cell the cursor goes to, and the cursor's byte offset inside it when the cursor
    -- is in that cell (not in the indentation or after the last pipe)
    local current = first
    local offset = nil
    if col then
        local k0 = 1
        for k = 1, #segments do
            if starts[k] <= col then
                k0 = k
            end
        end
        current = math.max(first, math.min(last, k0))
        if current == k0 then
            offset = col - starts[k0]
        end
    end

    local old_parts, new_parts = {}, {}
    local len = 0
    local target = 0
    local split = false
    for k, segment in ipairs(segments) do
        if k > 1 then
            table.insert(old_parts, '|')
            table.insert(new_parts, '|')
            len = len + 1
        end
        local kept, blank = segment, nil
        if k < first then
            blank = segment -- keep indentation as is
        elseif k > last then
            blank = ''      -- drop trailing whitespace
        else
            local width = vim.fn.strdisplaywidth(segment)
            local moved = ''
            if k == current and offset then
                -- text after the cursor moves to the new row, padding keeps the column width
                local before = segment:sub(1, offset)
                moved = vim.trim(segment:sub(offset + 1))
                if moved ~= '' then
                    kept = before .. string.rep(' ', width - vim.fn.strdisplaywidth(before))
                    split = true
                end
            end
            -- padding space after the pipe: "| x"
            local lead = (k > 1 and width > 1) and ' ' or ''
            blank = lead .. moved .. string.rep(' ', math.max(0, width - #lead - vim.fn.strdisplaywidth(moved)))
            if k == current then
                target = len + #lead
            end
        end
        table.insert(old_parts, kept)
        table.insert(new_parts, blank)
        len = len + #blank
    end

    local lines = { table.concat(new_parts) }
    if split then
        table.insert(lines, 1, table.concat(old_parts))
    end
    vim.api.nvim_buf_set_lines(0, split and row - 1 or row, row, false, lines)
    vim.api.nvim_win_set_cursor(0, { row + 1, target })
    return true
end

---Insert mode: in a table, add a row below, move the text after the cursor in the
---current cell into the same cell of the new row and put the cursor before it;
---otherwise act as <CR>.
M.new_line = function()
    if not insert_row(vim.api.nvim_win_get_cursor(0)[2]) then
        vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes('<CR>', true, false, true), 'n', false)
    end
end

---Normal mode: in a table, add an empty row below and start insert mode at the start
---of its first cell; otherwise act as "o" (keeping the count).
M.new_row = function()
    if insert_row(nil) then
        vim.cmd.startinsert()
    else
        vim.api.nvim_feedkeys((vim.v.count > 0 and vim.v.count or '') .. 'o', 'n', false)
    end
end

return M
