local snacks = require("snacks")
-- TODO: Move all coloring to it's own file.
-- It's importatnt that the nord theme coloring is
-- caled last.
-- Enable True color support
vim.opt.termguicolors = true

-- Setup copy/paste for Windows
vim.o.clipboard = vim.o.clipboard .. "unnamedplus"
vim.g.clipboard = {
    name = "pbcopy/paste",
    copy = { ["+"] = "pbcopy", ["*"] = "pbcopy" },
    paste = { ["+"] = "pbpaste", ["*"] = "pbpaste" },
    cache_enabled = 0,
}

-- cmd options
-- require("vim._extui").enable({})
vim.o.cmdheight = 1

-- Width limit
vim.wo.colorcolumn = "80"

-- Set Color
vim.cmd("highlight ColorColumn guifg=#4C566A")
vim.api.nvim_create_autocmd("ColorScheme", {
    callback = function()
        vim.api.nvim_set_hl(0, "ExtraWhitespace", { bg = "#BF616A" })
        vim.api.nvim_set_hl(0, "NonText", { fg = "#838996" })
    end,
})
vim.cmd.colorscheme("nord")

-- Set up default tabs
local setDefaults = function()
    local fileType = vim.bo.filetype
    if fileType == "make" or fileType == "go" then
        vim.o.expandtab = false -- use tab instead of space
    elseif fileType == "yaml" or fileType == "scala" or fileType == "terraform" then
        -- Tab settings
        vim.o.tabstop = 2
        vim.o.softtabstop = 2 -- set number of spaces, but treat as one object
        vim.o.shiftwidth = 2 -- set width for 'enter' after tabbed line
        vim.o.expandtab = true -- use spaces instead of tab
    else
        -- Tab settings
        vim.o.tabstop = 4
        vim.o.softtabstop = 4 -- set number of spaces, but treat as one object
        vim.o.shiftwidth = 4 -- set width for 'enter' after tabbed line
        vim.o.expandtab = true -- use spaces instead of tab
    end

    -- Auto resize windows when window changes size
    vim.api.nvim_create_autocmd("VimResized", {
        command = "wincmd =",
    })

    -- Auto-indent configurations
    vim.o.autoindent = false -- Disable auto-indentation
    vim.bo.autoindent = false -- Ensure local buffer autoindent is off
    vim.cmd("filetype indent off") -- Disable filetype-specific indentation
    -- Adjust formatoptions
    vim.opt.formatoptions:remove({ "c", "r", "o" }) -- Remove auto-commenting and auto-wrapping
end
setDefaults()

local defaultGroup = vim.api.nvim_create_augroup("DefaultTabSettings", { clear = true })
vim.api.nvim_create_autocmd({ "BufEnter" }, {
    group = defaultGroup,
    pattern = "*",
    callback = setDefaults,
})

-- Set short message (a)ll and (t)runcate filename
vim.o.shortmess = "at"

-- Set window boarder to rounded
vim.o.winborder = "rounded"

-- Each file buffer's window follows its file's dir (window-local :lcd), while the
-- global cwd stays at the opened file's git root (opencode uses the global cwd).
local function lcd_to_file_dir()
    if vim.bo.buftype ~= "" or vim.api.nvim_buf_get_name(0) == "" then
        return
    end
    local dir = vim.fn.expand("%:p:h")
    if vim.fn.isdirectory(dir) == 1 then
        vim.cmd.lcd(dir)
    end
end

local lcdGroup = vim.api.nvim_create_augroup("AutoLcd", { clear = true })
vim.api.nvim_create_autocmd("BufEnter", {
    group = lcdGroup,
    callback = lcd_to_file_dir,
})

-- Pin the global cwd once, at the first buffer inside a git repo. VimEnter may see no
-- repo (bare nvim, dashboard, async open), so keep trying on BufEnter until one is
-- found; returning true then deletes this autocmd.
vim.api.nvim_create_autocmd({ "VimEnter", "BufEnter" }, {
    group = lcdGroup,
    callback = function()
        local root = vim.fs.root(0, ".git")
        if root then
            vim.cmd.cd(root)
            -- :cd clears the window-local dir the initial BufEnter set
            lcd_to_file_dir()
            return true
        end
    end,
})

-- Turn of swap files
vim.opt.swapfile = false

-- Folding
vim.wo.foldmethod = "indent"
vim.wo.foldenable = false

-- Set to only one status line
vim.o.laststatus = 3

-- For obsidian
vim.o.conceallevel = 2
vim.api.nvim_set_hl(0, "@markup.raw.markdown_inline", { bg = "#3B4252" })

-- Highlighting for white space
local whiteGroup =
    vim.api.nvim_create_augroup("MyCustomWhiteSpaceHighlights", { clear = true })
vim.api.nvim_create_autocmd({ "BufEnter", "ColorScheme" }, {
    group = whiteGroup,
    pattern = "*",
    callback = function()
        local fileType = vim.bo.filetype
        if
            fileType ~= ""
            and fileType ~= "dbee"
            and fileType ~= "snacks_picker_list"
            and fileType ~= "snacks_dashboard"
            and fileType ~= "opencode_terminal"
            and fileType ~= "snacks_terminal"
        then
            -- Only apply the highlight if the buffer has a filetype
            vim.fn.matchadd("ExtraWhitespace", "\\s\\+$")
        end
    end,
})

-- Clean out all trailing ExtraWhitespace, and tabs
vim.api.nvim_create_user_command("Clean", function()
    local snacks = require("snacks")
    -- Clean out all trailing ExtraWhitespace, and tabs
    local ok, _ = pcall(function()
        vim.cmd("%s/\\t\\+$\\| \\+$//")
    end)
    if ok then
        snacks.notify.info("Found and removed all trailing whitespace")
    end
end, {})

-- Set show number as default
vim.wo.number = true
vim.wo.relativenumber = true

-- Disable mouse
require("nvim-utils").Mouse:new(false)
vim.api.nvim_create_user_command("MouseToggle", function()
    require("nvim-utils").Mouse:toggle()
end, {})

-- Open help in its own buffer, use ':H <args>'
vim.cmd([[command! -nargs=1 -complete=command -bar H help <args> | only]])

-- Center search
vim.o.scrolloff = 0

vim.o.diffopt = "internal,filler,closeoff,linematch:60"

-- Set filechar and colors for diff
vim.opt.fillchars:append("diff: ")
-- Tokyonight colors: https://github.com/folke/tokyonight.nvim/blob/775f82f08a3d1fb55a37fc6d3a4ab10cd7ed8a10/extras/lua/tokyonight_night.lua#L899
vim.api.nvim_set_hl(0, "DiffAdd", { bg = "#20303b" })
vim.api.nvim_set_hl(0, "DiffDelete", { bg = "#37222c" })
vim.api.nvim_set_hl(0, "DiffChange", { bg = "#1f2231" })
vim.api.nvim_set_hl(0, "DiffText", { bg = "#394b70" })

-- Store spellfile additions in the dotfiles repo (symlinked to ~/.config/nvim)
vim.opt.spellfile = vim.fn.stdpath("config") .. "/spell/en.utf-8.add"

-- Set spelling on for specific files
local auGroupSpelling =
    vim.api.nvim_create_augroup("nvim-spelling-custom", { clear = true })
vim.api.nvim_create_autocmd("FileType", {
    group = auGroupSpelling,
    pattern = { "markdown", "octo" },
    callback = function()
        vim.cmd("setlocal spell! spelllang=en_us")
    end,
})

-- Set configs for floaterm
local auGroupFloaterm =
    vim.api.nvim_create_augroup("nvim-floaterm-custom", { clear = true })
vim.api.nvim_create_autocmd("FileType", {
    group = auGroupFloaterm,
    pattern = { "floaterm", "snacks_terminal" },
    callback = function()
        -- What will happen on entry
        vim.keymap.del("t", "<C-j>")
        vim.keymap.del("t", "<C-k>")
        local mouseOption = vim.o.mouse
        vim.o.mouse = "a"
        -- What will happen on exit
        vim.api.nvim_create_autocmd("TermClose", {
            buffer = 0,
            once = true,
            callback = function()
                vim.keymap.set(
                    "t",
                    "<C-k>",
                    [[<C-\><C-n>]],
                    { noremap = true, silent = true }
                )
                vim.keymap.set("t", "<C-j>", "<Enter>", { noremap = true })
                vim.o.mouse = mouseOption
            end,
        })
    end,
})
-- Function to set the executor based on file type
local function defineMake(args)
    local filetype = vim.bo.filetype
    if filetype == "python" then
        snacks.terminal.open(
            vim.fn.exepath("python3") .. " " .. vim.api.nvim_buf_get_name(0),
            { auto_close = false }
        )
    elseif filetype == "sh" then
        vim.cmd("!bash % " .. args)
    elseif filetype == "c" or filetype == "cpp" then
        vim.cmd("!make -C build && ./build/%< " .. args)
    elseif filetype == "scala" then
        vim.cmd("!scala % " .. args)
    elseif filetype == "haskell" then
        vim.cmd("!ghc -no-keep-hi-files -no-keep-o-files -o %:r % && ./%:r " .. args)
    elseif filetype == "lua" then
        snacks.terminal.open(
            vim.fn.exepath("luajit") .. " " .. vim.api.nvim_buf_get_name(0),
            { auto_close = false }
        )
    elseif filetype == "make" then
        vim.cmd("!make " .. args)
    elseif filetype == "go" then
        snacks.terminal.open(
            vim.fn.exepath("go") .. " run " .. vim.api.nvim_buf_get_name(0),
            { auto_close = false }
        )
    end
end

-- Create the :Make command
vim.api.nvim_create_user_command("Make", function(opts)
    defineMake(opts.args)
end, { nargs = "*" })

-- Open presentation
vim.api.nvim_create_user_command("Presentation", function(_)
    if vim.o.filetype == "markdown" then
        snacks.terminal.open("slides " .. vim.api.nvim_buf_get_name(0))
        return
    end
    snacks.notify.info("File is not markdown, can't present")
end, { nargs = "*" })

-- Set PYTHONPATH same as LSP
local function setPythonPathToRoot()
    local filetype = vim.bo.filetype
    local PYTHONPATH = nil

    if filetype == "python" then
        local client = vim.lsp.get_clients({ bufnr = 0, name = "ty" })[1]
        if client == nil then
            return PYTHONPATH
        end
        local cfg = client.config
        local root = cfg.root_dir
        if root == nil then
            return PYTHONPATH
        end
        local extra = vim.tbl_get(
            cfg.settings,
            "ty",
            "configuration",
            "environment",
            "extra-paths"
        ) or {}

        local paths = {}
        table.insert(paths, root)
        for _, p in ipairs(extra) do
            table.insert(paths, p)
        end
        PYTHONPATH = table.concat(paths, ":")
        vim.fn.setenv("PYTHONPATH", PYTHONPATH)
    end
    return PYTHONPATH
end

vim.api.nvim_create_user_command("PythonPath", function(opts)
    local root = setPythonPathToRoot()
    if root ~= nil then
        snacks.notify.info("PYTHONPATH set to: " .. root)
    end
end, { nargs = "*" })

local filetypeAC =
    vim.api.nvim_create_augroup("python-path-autocommands", { clear = true })
vim.api.nvim_create_autocmd("LspAttach", {
    group = filetypeAC,
    callback = function(args)
        local client = vim.lsp.get_client_by_id(args.data.client_id)
        if client.name == "ty" then
            setPythonPathToRoot()
        end
    end,
})

-- Quickfix list
vim.api.nvim_create_autocmd("FileType", {
    pattern = "qf",
    callback = function()
        vim.api.nvim_buf_set_keymap(0, "n", "<C-j>", "", {
            noremap = true,
            silent = true,
            callback = function()
                local lineNumber = vim.fn.line(".")
                vim.cmd("cc " .. lineNumber)
            end,
        })
        vim.api.nvim_buf_set_keymap(0, "n", "cl", ":cclose<CR>", { silent = true })
    end,
})

-- treesitter auto install
vim.api.nvim_create_autocmd("FileType", {
    desc = "Enable treesitter and async-install parser if missing",
    callback = function(args)
        local treesitter = require("nvim-treesitter")
        local lang = vim.treesitter.language.get_lang(args.match)

        if not lang or not vim.list_contains(treesitter.get_available(), lang) then
            return
        end

        if vim.list_contains(treesitter.get_installed(), lang) then
            vim.treesitter.start(args.buf, lang)
            return
        end

        local mason_bin = vim.fn.stdpath("data") .. "/mason/bin"
        if not vim.env.PATH:find(vim.pesc(mason_bin), 1, false) then
            vim.env.PATH = vim.env.PATH .. ":" .. mason_bin
        end

        treesitter.install(lang):await(function(err)
            if err then
                vim.schedule(function()
                    vim.notify(
                        ("treesitter install failed for %s: %s"):format(lang, err),
                        vim.log.levels.ERROR
                    )
                end)
                return
            end

            vim.schedule(function()
                if vim.api.nvim_buf_is_valid(args.buf) then
                    pcall(vim.treesitter.start, args.buf, lang)
                end
            end)
        end)
    end,
})
