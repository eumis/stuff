-- Shows the copilot suggestion like ghost text, but to the right of the current
-- line instead of inside the code.
--
-- copilot.lua keeps doing the work (requests, debounce, accept keymaps), only its
-- ghost text is hidden and rendered in a float here. The float never takes focus.

local M = {}

-- part of the current window that the suggestion can cover
local MAX_WIDTH_RATIO = 0.5
-- columns between the last character of the line and the suggestion
local LINE_GAP = 50
-- same namespace and id as in copilot/suggestion/init.lua
local ns = vim.api.nvim_create_namespace("copilot.suggestion")
local extmark_id = 1

---@type integer?
local preview_buf
---@type integer?
local preview_win

local function close()
    local win = preview_win
    preview_win = nil
    if win and vim.api.nvim_win_is_valid(win) then
        vim.api.nvim_win_close(win, true)
    end
end

---Removes the indentation that all lines have in common
---@param lines string[]
---@return string[]
local function dedent(lines)
    local indent = math.huge
    for _, line in ipairs(lines) do
        if line:find("%S") then
            indent = math.min(indent, #line:match("^%s*"))
        end
    end
    if indent == math.huge then
        return lines
    end
    return vim.tbl_map(function(line) return line:sub(indent + 1) end, lines)
end

---Picks a place LINE_GAP columns after the line being edited. If there is not
---enough space, it moves left up to the window edge, but never covers the line.
---@param width integer
---@param height integer
---@return integer row, integer col, integer height
local function get_position(width, height)
    local win = vim.api.nvim_get_current_win()
    local win_height = vim.api.nvim_win_get_height(win)
    local cursor_row = vim.fn.winline() - 1

    local line_end = vim.fn.getwininfo(win)[1].textoff
        + vim.fn.strdisplaywidth(vim.api.nvim_get_current_line())
        - vim.fn.winsaveview().leftcol
    local max_col = vim.api.nvim_win_get_width(win) - width - 1 -- 1 for the border
    local col = math.min(line_end + LINE_GAP, max_col)
    local below = win_height - cursor_row - 1
    local above = cursor_row

    if line_end < col or (below < 1 and above < 1) then
        height = math.min(height, win_height)
        return math.min(cursor_row, win_height - height), col, height
    elseif below >= height or below >= above then
        return cursor_row + 1, col, math.min(height, below)
    end
    height = math.min(height, above)
    return cursor_row - height, col, height
end

---@param lines string[]
local function show(lines)
    local win = vim.api.nvim_get_current_win()
    local width = 1
    for _, line in ipairs(lines) do
        width = math.max(width, vim.fn.strdisplaywidth(line))
    end
    width = math.max(1, math.min(width, math.floor(vim.api.nvim_win_get_width(win) * MAX_WIDTH_RATIO)))

    local row, col, height = get_position(width, #lines)
    if height < #lines then
        local hidden = #lines - height + 1
        lines = vim.list_slice(lines, 1, height)
        lines[height] = ("… +%d lines"):format(hidden)
    end

    if not preview_buf or not vim.api.nvim_buf_is_valid(preview_buf) then
        preview_buf = vim.api.nvim_create_buf(false, true)
        vim.bo[preview_buf].undolevels = -1
    end
    vim.bo[preview_buf].tabstop = vim.bo.tabstop
    vim.api.nvim_buf_set_lines(preview_buf, 0, -1, false, lines)

    local config = {
        relative = "win",
        win = win,
        row = row,
        col = col,
        width = width,
        height = height,
        style = "minimal",
        border = { "", "", "", "", "", "", "", "│" }, -- only on the left
        focusable = false,
        zindex = 40, -- below completion menus
    }
    if preview_win and vim.api.nvim_win_is_valid(preview_win) then
        vim.api.nvim_win_set_config(preview_win, config)
    else
        config.noautocmd = true -- only allowed for new windows
        preview_win = vim.api.nvim_open_win(preview_buf, false, config)
    end

    -- set on every update, because style = "minimal" can reset them
    local options = vim.wo[preview_win][0] -- [0]: like :setlocal
    options.winhighlight = "NormalFloat:CopilotSuggestion,FloatBorder:CopilotSuggestion"
    options.wrap = false
    -- mark lines that don't fit
    options.list = true
    options.listchars = "tab:  ,extends:…"
end

---Passed to copilot as suggestion.suggestion_notification
---@param virt_text table first line of the suggestion, after the cursor
---@param virt_lines table the other lines
function M.on_suggestion(virt_text, virt_lines)
    if not vim.fn.mode():match("^[iR]") then
        return
    end

    local mark = vim.api.nvim_buf_get_extmark_by_id(0, ns, extmark_id, {})
    if not mark[1] then
        return -- dismissed in the meantime
    end

    local current = vim.api.nvim_buf_get_lines(0, mark[1], mark[1] + 1, false)[1] or ""
    local first = current:sub(1, mark[2]) .. virt_text[1][1]
    -- the annotation, like (1/3), is the last chunk after a " " chunk
    local annotation = virt_text[3] and virt_text[3][1]
    if #virt_lines == 0 then
        first = first .. current:sub(mark[2] + 1)
    end

    local lines = { first }
    for _, chunks in ipairs(virt_lines) do
        if chunks[2] then
            annotation = chunks[2][1]
        else
            lines[#lines + 1] = chunks[1][1]
        end
    end

    lines = dedent(lines)
    lines[#lines + 1] = annotation
    show(lines)
end

---Pauses or resumes automatic suggestions
function M.toggle()
    local suggestion = require("copilot.suggestion")
    local options = require("copilot.config").suggestion
    options.auto_trigger = not options.auto_trigger
    -- auto_trigger is only read on setup
    suggestion.teardown()
    suggestion.setup()

    if options.auto_trigger then
        suggestion.next()
    else
        suggestion.dismiss()
        close()
    end
    vim.api.nvim_echo({ { options.auto_trigger and "Copilot resumed" or "Copilot paused" } }, false, {})
end

---Call after require("copilot").setup()
function M.setup()
    local suggestion = require("copilot.suggestion")

    local update_preview = suggestion.update_preview
    ---@diagnostic disable-next-line: duplicate-set-field
    suggestion.update_preview = function(ctx)
        update_preview(ctx)
        -- Hide the ghost text, but keep the extmark: copilot uses it to check
        -- whether there is a suggestion to accept.
        local mark = vim.api.nvim_buf_get_extmark_by_id(0, ns, extmark_id, {})
        if mark[1] then
            vim.api.nvim_buf_set_extmark(0, ns, mark[1], mark[2], { id = extmark_id })
        end
    end

    local clear_preview = suggestion.clear_preview
    ---@diagnostic disable-next-line: duplicate-set-field
    suggestion.clear_preview = function()
        clear_preview()
        -- Every update starts with a clear, wait for the result to avoid flicker
        vim.schedule(function()
            if not suggestion.is_visible() then
                close()
            end
        end)
    end

    vim.api.nvim_create_autocmd("InsertLeave", {
        group = vim.api.nvim_create_augroup("UserCopilotPreview", { clear = true }),
        callback = close,
    })

    vim.keymap.set("i", "<C-c>", M.toggle, { desc = "Pause or resume copilot" })
end

return M
