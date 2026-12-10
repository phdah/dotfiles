local lib = require("phdah.plugins.lib")

local load = lib.once(function()
    lib.load({ "venn.nvim" })
    -- A 4th line style "r" (venn ships s/d/b): rounded corners, dashed lines.
    -- Keys are venn's up/down/left/right directions.
    local venn = require("venn")
    for dirs, ch in pairs({
        [" r r"] = "╭",
        [" rr "] = "╮",
        ["r  r"] = "╰",
        ["r r "] = "╯",
        ["  rr"] = "┄",
        ["rr  "] = "┆",
    }) do
        venn.set_line(vim.split(dirs, ""), ch)
    end
end)

----------------------------------------------------------------------------
-- Box colors. Plain text can't hold colors, so each color is its own line
-- style (which survives copy/paste and is visible to an LLM), and every
-- markdown window highlights the style's characters:
--   thin ┌─┐ default | double ╔═╗ green | heavy ┏━┓ yellow | dashed ╭┄╮ red
----------------------------------------------------------------------------
local styles = {
    VennGreen = { "#a3be8c", "[═║╔╗╚╝╠╣╦╩╬╒╓╕╖╘╙╛╜╞╟╡╢╤╥╧╨╪╫]" },
    VennYellow = {
        "#ebcb8b",
        "[━┃┏┓┗┛┣┫┳┻╋┍┎┑┒┕┖┙┚┝┞┟┠┡┢┥┦┧┨┩┪┭┮┯┰┱┲┵┶┷┸┹┺┽┾┿╀╁╂╃╄╅╆╇╈╉╊]",
    },
    VennRed = { "#bf616a", "[╭╮╰╯┄┆]" },
}

-- `:colorscheme` clears highlight groups, so (re)define them on every one.
-- `default` lets a user/colorscheme override them.
local function set_highlights()
    for group, style in pairs(styles) do
        vim.api.nvim_set_hl(0, group, { fg = style[1], default = true })
    end
    vim.api.nvim_set_hl(0, "VennSelect", { fg = "#88C0D0", bold = true, default = true })
    vim.api.nvim_set_hl(0, "VennNoVisual", {})
end
set_highlights()

-- Matches are window-local: add them when a window shows markdown, drop
-- them when it switches to something else.
local function colorize()
    local ids = vim.w.venn_matches
    if vim.bo.filetype == "markdown" and not ids then
        ids = {}
        for group, style in pairs(styles) do
            ids[#ids + 1] = vim.fn.matchadd(group, style[2])
        end
        vim.w.venn_matches = ids
    elseif vim.bo.filetype ~= "markdown" and ids then
        for _, id in ipairs(ids) do
            pcall(vim.fn.matchdelete, id)
        end
        vim.w.venn_matches = nil
    end
end

local group = vim.api.nvim_create_augroup("phdah.venn.colors", { clear = true })
vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = set_highlights })
vim.api.nvim_create_autocmd({ "BufWinEnter", "WinEnter", "FileType" }, { group = group, callback = colorize })

-- { window, line, virtual column } under the mouse, or nil when it's not
-- over the text area of `win` (when given): another window, the border,
-- statusline, number column, ... The virtual column is computed from the
-- screen column, since getmousepos()'s `column` stops at the end of the
-- text and draw mode works past it.
local function mouse_pos(win)
    local m = vim.fn.getmousepos()
    if m.line == 0 or (win and m.winid ~= win) then
        return nil
    end
    local info = vim.fn.getwininfo(m.winid)[1]
    local col = m.wincol - info.textoff + info.leftcol
    if col < 1 then
        return nil
    end
    return { m.winid, m.line, col }
end

-- Previews (box outline while selecting, arrow while right-dragging) are
-- colored extmark overlays, so the buffer never changes until you commit.
-- Vim's usual line-wise Visual highlight is hidden in draw mode via
-- 'winhighlight'. Highlights are (re)defined in enable(), since
-- `:colorscheme` clears them.
local ns = vim.api.nvim_create_namespace("phdah.venn.select")

-- Overlay `text` at virtual column `col` (1-based) of line `lnum` in `win`.
local function put(win, lnum, col, text)
    local leftcol = vim.api.nvim_win_call(win, vim.fn.winsaveview).leftcol
    vim.api.nvim_buf_set_extmark(vim.api.nvim_win_get_buf(win), ns, lnum - 1, 0, {
        virt_text = { { text, "VennSelect" } },
        virt_text_pos = "overlay",
        virt_text_win_col = col - 1 - leftcol,
    })
end

-- Character at each virtual column (1-based) of `line`, in one pass.
local function columns(line)
    local cols, col = {}, 1
    for ch in line:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        cols[col] = ch
        col = col + vim.api.nvim_strwidth(ch)
    end
    return cols
end

-- venn.parse() scans its whole charset per call, so cache it per char.
local parsed = {}
local function parse(ch)
    if parsed[ch] == nil then
        parsed[ch] = require("venn").parse(ch) or false
    end
    return parsed[ch] and vim.list_slice(parsed[ch]) or { " ", " ", " ", " " }
end

-- Character venn has for `ch` plus a line in each of `dirs` (venn's
-- directions: 1-4 is up/down/left/right), or nil when it has none.
local function merge(ch, dirs)
    local o = parse(ch)
    for _, d in ipairs(dirs) do
        o[d] = "s"
    end
    return require("venn").gen(o)
end

-- Right-drag draws an arrow from press to release. A left click while
-- dragging drops a waypoint at the mouse and the arrow carries on from
-- there, so it can have any number of legs. Each leg starts along the axis
-- of its first move away from its start (the larger change on a diagonal,
-- horizontal on a tie) and bends once to reach the mouse; going back to the
-- leg's start picks the axis again. If that L runs into anything drawn, the
-- leg is routed around it instead (see route()). venn joins the corners and
-- puts the arrowhead on the last segment, pointing in the drag direction;
-- the preview mimics that.
-- If the mouse leaves the window's text area mid-drag, the arrow stays at
-- the last valid position (`arrow_end`) instead of going out of bounds.
-- `points` are the press and the waypoints, `axes` the axis ("h" or "v") of
-- each finished leg and `axis` that of the leg being dragged. `box` is the
-- visible text area, the only place a route may go, and `solid[line][col]`
-- says what is drawn there (read once per press: the buffer only changes on
-- release).
local points, axes, axis, arrow_end, box, solid
local function arrow_press()
    arrow_end = mouse_pos()
    points = arrow_end and { arrow_end }
    axes, axis = {}, nil
    if not arrow_end then
        return
    end
    local win = arrow_end[1]
    local info = vim.fn.getwininfo(win)[1]
    local buf = vim.api.nvim_win_get_buf(win)
    box = {
        info.topline,
        math.min(info.botline, vim.api.nvim_buf_line_count(buf)),
        info.leftcol + 1,
        info.leftcol + info.width - info.textoff,
    }
    solid = setmetatable({}, {
        __index = function(rows, l)
            local row = {}
            local line = vim.api.nvim_buf_get_lines(buf, l - 1, l, false)[1] or ""
            for col, ch in pairs(columns(line)) do
                if ch ~= " " then
                    -- both cells of a double-width character
                    for c = col, col + vim.api.nvim_strwidth(ch) - 1 do
                        row[c] = true
                    end
                end
            end
            rows[l] = row
            return row
        end,
    })
end

-- Axis of a leg that first moves from `a` to `b`.
local function pick_axis(a, b)
    return math.abs(b[2] - a[2]) > math.abs(b[3] - a[3]) and "v" or "h"
end

local function sign(n)
    return n > 0 and 1 or n < 0 and -1 or 0
end

-- The L from `a` to `b` (points { win, line, col }) that starts along `ax`,
-- as a list of { line, col } corners.
local function ell(a, b, ax)
    local corner = ax == "h" and { a[2], b[3] } or { b[2], a[3] }
    return { { a[2], a[3] }, corner, { b[2], b[3] } }
end

-- Call `fn(line, col)` for each cell after `p` up to `q` (a straight run),
-- stopping at the first call that returns false; false then, else true.
local function cells(p, q, fn)
    local dl, dc = sign(q[1] - p[1]), sign(q[2] - p[2])
    local l, c = p[1], p[2]
    while l ~= q[1] or c ~= q[2] do
        l, c = l + dl, c + dc
        if fn(l, c) == false then
            return false
        end
    end
    return true
end

-- Whether every cell after `p` up to `q` (a straight run) is open.
local function run_open(open, p, q)
    return cells(p, q, open)
end

-- venn's directions (1-4 up/down/left/right) as line/column steps, and the
-- ones a path may take after arriving in one: straight on or turn.
local DL, DC = { -1, 1, 0, 0 }, { 0, 0, -1, 1 }
local NEXT = { { 1, 3, 4 }, { 2, 3, 4 }, { 3, 1, 2 }, { 4, 1, 2 } }
-- Cost of a bend, much more than any run of steps; a step costs 2 and
-- starting off the locked axis 1, so that only breaks ties. SEQ spaces costs
-- in a heap key so equal costs pop in push order (up to 2^22 pushes).
local BEND, STEP, SEQ = 1e6, 2, 2 ^ 22

-- Corners { line, col } of the route from `a` to `b` (points { win, line,
-- col }) that avoids what `blocked(line, col)` says is taken, within `bounds`
-- ({ line1, line2, col1, col2 }); the cells of `a` and `b` are always open.
-- The L that starts along `ax` is used when it is clear. Otherwise a
-- Dijkstra search over (cell, heading) finds the route with the fewest
-- bends, then the fewest steps, then the one that starts along `ax`, and
-- gives nil when there is none.
local function route(blocked, a, b, ax, bounds)
    local function open(l, c)
        return (l == a[2] and c == a[3]) or (l == b[2] and c == b[3]) or not blocked(l, c)
    end
    local path = ell(a, b, ax)
    if run_open(open, path[1], path[2]) and run_open(open, path[2], path[3]) then
        return path
    end

    local l1, l2, c1, c2 = unpack(bounds)
    local function inside(l, c)
        return l >= l1 and l <= l2 and c >= c1 and c <= c2
    end
    if not (inside(a[2], a[3]) and inside(b[2], b[3])) then
        return nil
    end
    local width = c2 - c1 + 1
    local function id(l, c, d)
        return ((l - l1) * width + (c - c1)) * 4 + d
    end
    local function decode(s)
        local q = s - 1
        local cell = math.floor(q / 4)
        return l1 + math.floor(cell / width), c1 + cell % width, q % 4 + 1
    end

    -- binary heap of ids by cost, equal costs in push order
    local keys, ids, n, seq = {}, {}, 0, 0
    local function push(cost, s)
        seq = seq + 1
        local key, i = cost * SEQ + seq, n + 1
        n = i
        while i > 1 and keys[math.floor(i / 2)] > key do
            local p = math.floor(i / 2)
            keys[i], ids[i] = keys[p], ids[p]
            i = p
        end
        keys[i], ids[i] = key, s
    end
    local function pop()
        local key, s = keys[1], ids[1]
        local last_key, last_id = keys[n], ids[n]
        n = n - 1
        local i = 1
        while i * 2 <= n do
            local c = i * 2
            if c < n and keys[c + 1] < keys[c] then
                c = c + 1
            end
            if keys[c] >= last_key then
                break
            end
            keys[i], ids[i] = keys[c], ids[c]
            i = c
        end
        keys[i], ids[i] = last_key, last_id
        return math.floor(key / SEQ), s
    end

    local dist, prev = {}, {}
    for d = 1, 4 do
        local s = id(a[2], a[3], d)
        dist[s] = (d <= 2) == (ax == "v") and 0 or 1
        push(dist[s], s)
    end
    while n > 0 do
        local cost, s = pop()
        if cost == dist[s] then
            local l, c, d = decode(s)
            if l == b[2] and c == b[3] then
                -- corners are where the heading changes, found going back
                local corners = { { b[2], b[3] } }
                while prev[s] do
                    s = prev[s]
                    local pl, pc, pd = decode(s)
                    if pd ~= d then
                        corners[#corners + 1] = { pl, pc }
                    end
                    d = pd
                end
                corners[#corners + 1] = { a[2], a[3] }
                for i = 1, math.floor(#corners / 2) do
                    local j = #corners + 1 - i
                    corners[i], corners[j] = corners[j], corners[i]
                end
                return corners
            end
            for _, nd in ipairs(NEXT[d]) do
                local nl, nc = l + DL[nd], c + DC[nd]
                if inside(nl, nc) and open(nl, nc) then
                    local nid = id(nl, nc, nd)
                    local ncost = cost + STEP + (nd ~= d and BEND or 0)
                    if ncost < (dist[nid] or math.huge) then
                        dist[nid], prev[nid] = ncost, s
                        push(ncost, nid)
                    end
                end
            end
        end
    end
    return nil
end

-- The straight segments { line1, col1, line2, col2 } the arrow ending at
-- `stop` is drawn with, in order, each as venn's :VBox from tail to head.
-- A leg is routed around what is drawn and around the legs before it
-- (their cells are `taken`), and is its plain L when there is no route.
local function arrow_segments(stop)
    local segs, taken = {}, {}
    local function blocked(l, c)
        return (taken[l] and taken[l][c]) or solid[l][c]
    end
    local function mark(l, c)
        taken[l] = taken[l] or {}
        taken[l][c] = true
    end
    for i, a in ipairs(points) do
        local b = points[i + 1] or stop
        local ax = axes[i] or axis or pick_axis(a, b)
        local path = route(blocked, a, b, ax, box) or ell(a, b, ax)
        for j = 2, #path do
            local p, q = path[j - 1], path[j]
            if p[1] ~= q[1] or p[2] ~= q[2] then
                segs[#segs + 1] = { p[1], p[2], q[1], q[2] }
                mark(p[1], p[2])
                cells(p, q, mark)
            end
        end
    end
    return segs
end

-- Overlay what :VBox would draw for `segs`, simulated cell by cell on a
-- sparse copy of the buffer: a segment's tail and head merge with the
-- character there (venn's parse/gen) and the head is an arrowhead when it
-- can't.
local function arrow_draw(win, segs)
    local buf = vim.api.nvim_win_get_buf(win)
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    local base, drawn = {}, {}
    local function get(l, c)
        if not base[l] then
            local line = vim.api.nvim_buf_get_lines(buf, l - 1, l, false)[1]
            base[l] = columns(line or "")
        end
        return (drawn[l] or {})[c] or base[l][c] or " "
    end
    for _, s in ipairs(segs) do
        local l1, c1, l2, c2 = unpack(s)
        local len = math.abs(l2 - l1) + math.abs(c2 - c1)
        local dl, dc = (l2 - l1) / len, (c2 - c1) / len
        -- venn's directions (1-4 up/down/left/right): tail towards head
        local fwd = dl > 0 and 2 or dl < 0 and 1 or dc > 0 and 4 or 3
        local back, arrow = ({ 2, 1, 4, 3 })[fwd], ({ "▲", "▼", "◄", "►" })[fwd]
        for i = 0, len do
            local l, c = l1 + dl * i, c1 + dc * i
            local ch = dl ~= 0 and "│" or "─"
            if i == 0 then
                ch = merge(get(l, c), { fwd }) or ch
            elseif i == len then
                ch = merge(get(l, c), { back }) or arrow
            end
            drawn[l] = drawn[l] or {}
            drawn[l][c] = ch
        end
    end
    for l, row in pairs(drawn) do
        for c, ch in pairs(row) do
            put(win, l, c, ch)
        end
    end
end

-- Follow the mouse and lock the axis of the current leg on its first move.
local function arrow_track()
    local from = points[#points]
    arrow_end = mouse_pos(from[1]) or arrow_end
    if arrow_end[2] == from[2] and arrow_end[3] == from[3] then
        axis = nil
    else
        axis = axis or pick_axis(from, arrow_end)
    end
end
local function arrow_drag()
    if not points then
        return
    end
    arrow_track()
    arrow_draw(points[1][1], arrow_segments(arrow_end))
end
-- A click before the current leg has moved has nothing to drop.
local function arrow_waypoint()
    arrow_track()
    if axis then
        points[#points + 1] = arrow_end
        axes[#axes + 1] = axis
        axis = nil
    end
end
local function arrow_release()
    if not points then
        return
    end
    local win = points[1][1]
    local segs = arrow_segments(mouse_pos(win) or arrow_end)
    points = nil
    vim.api.nvim_buf_clear_namespace(vim.api.nvim_win_get_buf(win), ns, 0, -1)
    local keys = ""
    for _, s in ipairs(segs) do
        keys = keys .. ("%dG%d|<C-v>%dG%d|:VBox<CR>"):format(unpack(s))
    end
    if keys ~= "" then
        vim.cmd("silent normal! " .. vim.keycode(keys))
    end
end

-- Blank out everything on/inside the selected rectangle (visual `d` in
-- draw mode). Characters become spaces so the rest of the drawing doesn't
-- shift; trailing whitespace is trimmed. One undo step.
local function erase()
    local l1, l2 = vim.fn.line("v"), vim.fn.line(".")
    local c1, c2 = vim.fn.virtcol("v"), vim.fn.virtcol(".")
    if vim.fn.mode() == "V" then
        c1, c2 = 1, math.huge
    end
    l1, l2 = math.min(l1, l2), math.max(l1, l2)
    c1, c2 = math.min(c1, c2), math.max(c1, c2)
    vim.cmd("normal! " .. vim.keycode("<Esc>"))
    local lines = vim.api.nvim_buf_get_lines(0, l1 - 1, l2, false)
    for i, line in ipairs(lines) do
        local out, col = {}, 1
        for ch in line:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
            local w = vim.api.nvim_strwidth(ch)
            out[#out + 1] = (col >= c1 and col <= c2) and string.rep(" ", w) or ch
            col = col + w
        end
        lines[i] = (table.concat(out):gsub("%s+$", ""))
    end
    vim.api.nvim_buf_set_lines(0, l1 - 1, l2, false, lines)
end

-- Buffer-local "draw mode": HJKL draw lines (arrowheads are added where a
-- line ends), in visual mode w/g/y/r draw a box around the selection
-- (keyboard <C-v> or a left mouse drag) in one of the color styles above
-- and d erases it, and a right mouse drag draws an arrow (a left click
-- mid-drag adds a bend). Mouse is globally off in settings.lua, so it's
-- switched on only while drawing and restored afterwards.
local maps = {
    { "n", "H", "<C-v>h:VBox<CR>" },
    { "n", "J", "<C-v>j:VBox<CR>" },
    { "n", "K", "<C-v>k:VBox<CR>" },
    { "n", "L", "<C-v>l:VBox<CR>" },
    -- The *O variants draw "over": existing lines they cross are merged
    -- (┼, ├, ...) instead of being overwritten, where venn has a character
    -- for that mix of styles.
    { "v", "w", ":VBoxO<CR>" }, -- thin, default color
    { "v", "g", ":VBoxDO<CR>" }, -- double, green
    { "v", "y", ":VBoxHO<CR>" }, -- heavy, yellow
    { "v", "r", ":<C-u>lua require('venn').draw_box_over('r')<CR>" }, -- dashed, red
    { "v", "d", erase },
}

-- While an arrow is being drawn, left clicks (and their releases) drop
-- waypoints instead of moving the cursor; otherwise they act as usual.
local function unless_arrow(key, on_arrow)
    return function()
        if not points then
            return key
        end
        if on_arrow then
            on_arrow()
        end
        return ""
    end
end

-- A second right click within 'mousetime' arrives as <2-RightMouse>, which
-- (unmapped) opens the default PopUp menu, and click counts carry over to
-- the drag and the release (and to the left clicks).
local expr = { expr = true }
for _, count in ipairs({ "", "2-", "3-", "4-" }) do
    local function key(name)
        return "<" .. count .. name .. ">"
    end
    table.insert(maps, { "n", key("RightMouse"), arrow_press })
    table.insert(maps, { "n", key("RightDrag"), arrow_drag })
    table.insert(maps, { "n", key("RightRelease"), arrow_release })
    local click, release = key("LeftMouse"), key("LeftRelease")
    table.insert(maps, { "n", click, unless_arrow(click, arrow_waypoint), expr })
    table.insert(maps, { "n", release, unless_arrow(release), expr })
end

-- Character `w` (VBoxO) will put at virtual column `col` (`cols` from
-- columns()): the existing character's line directions (venn's
-- parse/gen; index 1-4 is up/down/left/right) plus `dirs`. Mirrors venn's
-- draw_box_over().
local function merged(cols, col, dirs)
    return merge(cols[col] or " ", dirs) or merge(" ", dirs)
end

-- While in visual mode, outline the box w/g/y/r would draw (in the thin
-- style, since the key isn't known yet), crossings included.
local function preview(buf)
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    if not vim.fn.mode():find("^[vV\22]") then
        return
    end
    local win = vim.api.nvim_get_current_win()
    local l1, l2 = vim.fn.line("v"), vim.fn.line(".")
    local c1, c2 = vim.fn.virtcol("v"), vim.fn.virtcol(".")
    l1, l2 = math.min(l1, l2), math.max(l1, l2)
    c1, c2 = math.min(c1, c2), math.max(c1, c2)
    local w = c2 - c1 + 1
    if l1 == l2 then
        put(win, l1, c1, string.rep("─", w))
        return
    elseif w == 1 then
        for l = l1, l2 do
            put(win, l, c1, "│")
        end
        return
    end
    local lines = vim.api.nvim_buf_get_lines(buf, l1 - 1, l2, false)
    local function border(line, first, last)
        local cols = columns(line)
        local text = { merged(cols, c1, first) }
        for c = c1 + 1, c2 - 1 do
            text[#text + 1] = merged(cols, c, { 3, 4 })
        end
        text[#text + 1] = merged(cols, c2, last)
        return table.concat(text)
    end
    put(win, l1, c1, border(lines[1], { 2, 4 }, { 2, 3 }))
    put(win, l2, c1, border(lines[#lines], { 1, 4 }, { 1, 3 }))
    for l = l1 + 1, l2 - 1 do
        local cols = columns(lines[l - l1 + 1])
        put(win, l, c1, merged(cols, c1, { 1, 2 }))
        put(win, l, c2, merged(cols, c2, { 1, 2 }))
    end
end

-- `win` is the window whose window-local options get changed; pass nil
-- when that window is already gone (nothing to undo then).
local function enable(buf, win)
    load()
    if vim.b[buf].venn_enabled then
        return
    end
    for _, m in ipairs(maps) do
        local opts = vim.tbl_extend("force", { buffer = buf, silent = true }, m[4] or {})
        vim.keymap.set(m[1], m[2], m[3], opts)
    end
    vim.api.nvim_create_autocmd({ "CursorMoved", "ModeChanged" }, {
        group = vim.api.nvim_create_augroup("phdah.venn.select." .. buf, { clear = true }),
        buffer = buf,
        callback = function()
            preview(buf)
        end,
    })
    vim.b[buf].venn_ve = vim.wo[win].virtualedit
    vim.b[buf].venn_whl = vim.wo[win].winhighlight
    vim.b[buf].venn_mouse = vim.o.mouse
    vim.wo[win].virtualedit = "all"
    local whl = vim.wo[win].winhighlight
    vim.wo[win].winhighlight = (whl ~= "" and whl .. "," or "") .. "Visual:VennNoVisual"
    vim.o.mouse = "a"
    vim.b[buf].venn_enabled = true
end

local function disable(buf, win)
    if not vim.b[buf].venn_enabled then
        return
    end
    for _, m in ipairs(maps) do
        vim.keymap.del(m[1], m[2], { buffer = buf })
    end
    vim.api.nvim_del_augroup_by_name("phdah.venn.select." .. buf)
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    points = nil
    if win then
        vim.wo[win].virtualedit = vim.b[buf].venn_ve
        vim.wo[win].winhighlight = vim.b[buf].venn_whl
    end
    vim.o.mouse = vim.b[buf].venn_mouse
    vim.b[buf].venn_enabled = nil
end

vim.keymap.set("n", "<leader>D", function()
    local buf, win = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
    if vim.b[buf].venn_enabled then
        disable(buf, win)
        vim.notify("Draw mode off")
    else
        enable(buf, win)
        vim.notify("Draw mode on")
    end
end, { desc = "(D)raw mode toggle (venn)" })

----------------------------------------------------------------------------
-- Draw scratch pad: one persistent (file-backed, survives restarts) snacks
-- scratch buffer in a float, opened with draw mode on. Padded to
-- `PAD_LINES` lines, since the cursor can only go past the end of a line,
-- not past the last line. <leader>ld again (or q) closes it.
----------------------------------------------------------------------------
local PAD_LINES = 50

local function pad(buf, win)
    local lines = math.max(PAD_LINES, vim.api.nvim_win_get_height(win))
    local missing = lines - vim.api.nvim_buf_line_count(buf)
    if missing > 0 then
        vim.api.nvim_buf_set_lines(buf, -1, -1, false, vim.split(string.rep("\n", missing - 1), "\n"))
    end
end

vim.keymap.set("n", "<leader>ld", function()
    local win = Snacks.scratch.open({
        name = "Draw",
        ft = "markdown",
        filekey = { cwd = false, branch = false, count = false },
        win = {
            width = 0.8, -- fractions of the editor size
            height = 0.8,
            wo = { colorcolumn = "" },
        },
    })
    if not win then
        return -- it was already open, so snacks closed it instead
    end
    local buf = win.buf
    local function clear()
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, {})
        pad(buf, win.win)
    end
    pad(buf, win.win)
    enable(buf, win.win)
    -- Only the scratch buffer gets these, so they never leak elsewhere.
    vim.keymap.set("n", "<leader>r", clear, { buffer = buf, desc = "(r)eset draw scratch pad" })
    vim.api.nvim_create_autocmd("WinClosed", {
        pattern = tostring(win.win),
        once = true,
        callback = function()
            disable(buf, nil)
        end,
    })
    vim.api.nvim_buf_create_user_command(buf, "DrawClear", clear, { desc = "Reset the draw scratch pad to empty lines" })
end, { desc = "(l) (d)raw scratch pad in floating window" })
