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

---Fill a cell of the given display width with text, keeping the padding space after the pipe
---@param k integer segment index of the cell
---@param width integer display width of the cell
---@param text string
---@return string cell
---@return integer lead byte length of the padding before text
local function fill_cell(k, width, text)
    local lead = (k > 1 and width > 1) and ' ' or '' -- "| x"
    return lead .. text .. string.rep(' ', math.max(0, width - #lead - vim.fn.strdisplaywidth(text))), #lead
end

---Move the cursor to the next table row, inserting a new row below the current line
---unless reuse_empty is set and the same cell of the next row is empty.
---With col, text after col in its cell moves to that cell of the next row.
---@param col integer? 0-based byte column whose cell the cursor goes to; nil for the first cell
---@param reuse_empty boolean? move into an empty cell of the next row instead of inserting a row
---@return boolean moved false when the current line is not a table row
local function insert_row(col, reuse_empty)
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

    -- text after the cursor moves to the next row, padding keeps the column width
    local moved = ''
    local kept_line = nil
    if offset then
        local segment = segments[current]
        local before = segment:sub(1, offset)
        moved = vim.trim(segment:sub(offset + 1))
        if moved ~= '' then
            local padding = string.rep(' ', vim.fn.strdisplaywidth(segment) - vim.fn.strdisplaywidth(before))
            kept_line = line:sub(1, starts[current] + offset) .. padding
                .. line:sub(starts[current] + #segment + 1)
        end
    end
    local lines = { kept_line }
    local from = kept_line and row - 1 or row

    -- the next row of the same table with the same cells, when its cell is empty
    if reuse_empty then
        local next_line = vim.api.nvim_buf_get_lines(0, row, row + 1, false)[1]
        if next_line then
            local next_segments, next_starts = split_row(next_line)
            local cell = next_segments[current]
            if #next_segments == #segments and cell:match('^%s*$') and in_table(row + 1, next_line) then
                local filled, lead = fill_cell(current, vim.fn.strdisplaywidth(cell), moved)
                local start = next_starts[current]
                table.insert(lines, next_line:sub(1, start) .. filled .. next_line:sub(start + #cell + 1))
                vim.api.nvim_buf_set_lines(0, from, row + 1, false, lines)
                vim.api.nvim_win_set_cursor(0, { row + 1, start + lead })
                return true
            end
        end
    end

    local parts = {}
    local len = 0
    local target = 0
    for k, segment in ipairs(segments) do
        if k > 1 then
            table.insert(parts, '|')
            len = len + 1
        end
        local blank
        if k < first then
            blank = segment -- keep indentation as is
        elseif k > last then
            blank = ''      -- drop trailing whitespace
        else
            local lead
            blank, lead = fill_cell(k, vim.fn.strdisplaywidth(segment), k == current and moved or '')
            if k == current then
                target = len + lead
            end
        end
        table.insert(parts, blank)
        len = len + #blank
    end

    table.insert(lines, table.concat(parts))
    vim.api.nvim_buf_set_lines(0, from, row, false, lines)
    vim.api.nvim_win_set_cursor(0, { row + 1, target })
    return true
end

---Insert mode: in a table, move the text after the cursor in the current cell into
---the same cell of the next row and put the cursor before it. The next row is reused
---when that cell is empty, otherwise a new row is inserted. Outside a table act as <CR>.
M.new_line = function()
    if not insert_row(vim.api.nvim_win_get_cursor(0)[2], true) then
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
