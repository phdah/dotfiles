local lib = require("phdah.plugins.lib")

-- Patches blink-cmp-git (the "Git" source, used for octo/commit message
-- completion) so it understands octo buffers opened by URL. Kept local to this
-- file since it's purely config glue for blink, not an independent plugin
-- concern.
local function patch_git_utils()
    local utils = require("blink-cmp-git.utils")

    -- octo names buffers opened by URL octo://<host>/<owner>/<repo>/..., others
    -- octo://<owner>/<repo>/...; owners can't contain dots, so a dotted first
    -- segment is a host (same rule as octo's commands.lua).
    local function octo_host_and_repo()
        if vim.bo.filetype ~= "octo" then
            return nil, nil
        end
        local path = vim.fn.expand("%:p:h"):match("^octo://(.*)") or ""
        local host, owner, repo = path:match("^([^/]*%.[^/]*)/([^/]+)/([^/]+)")
        if not host then
            owner, repo = path:match("^([^/]+)/([^/]+)")
        end
        if not (owner and repo) then
            return nil, nil
        end
        return host or require("octo.utils").get_remote_host(), owner .. "/" .. repo
    end

    -- The plugin parses the octo buffer name itself and mistakes the host for
    -- the owner. Patch its utils, which every Git source request goes through.
    utils.get_repo_owner_and_repo_from_octo = function()
        local _, repo = octo_host_and_repo()
        return repo or ""
    end

    local plugin_get_repo_host = utils.get_repo_host
    utils.get_repo_host = function()
        return octo_host_and_repo() or plugin_get_repo_host()
    end

    local plugin_get_repo_path = utils.get_git_repo_absolute_path
    utils.get_git_repo_absolute_path = function()
        local _, repo = octo_host_and_repo()
        return repo and ("octo://" .. repo) or plugin_get_repo_path()
    end
end

local load = lib.once(function()
    lib.load({ "LuaSnip", "blink.compat", "blink-emoji.nvim", "blink-cmp-git", "blink.cmp" })
    require("blink.compat").setup({ impersonate_nvim_cmp = false, debug = false })
    patch_git_utils()

    require("blink-cmp").setup({
        enabled = function()
            if vim.bo.buftype ~= "prompt" then
                return true
            end
            -- cmp-dap is lazy-loaded (see plugins/dap.lua), so it may
            -- not be on the runtimepath yet - any other "prompt"
            -- buftype buffer (e.g. a snacks picker input) can trigger
            -- this `enabled` check. If cmp-dap was never loaded, DAP
            -- was never touched this session, so this can't be a dap
            -- buffer.
            local ok, cmp_dap = pcall(require, "cmp_dap")
            return ok and cmp_dap.is_dap_buffer()
        end,
        appearance = { use_nvim_cmp_as_default = true, nerd_font_variant = "mono" },
        completion = {
            accept = { auto_brackets = { enabled = true } },
            documentation = {
                auto_show = true,
                auto_show_delay_ms = 250,
                treesitter_highlighting = true,
                window = { border = "rounded" },
            },
        },
        snippets = { preset = "luasnip" },
        sources = {
            -- remember to enable your providers here
            default = { "lsp", "path", "snippets", "buffer", "emoji" },
            per_filetype = {
                -- Dap
                ["dap-repl"] = { "dap" },
                ["dapui_watches"] = { "dap" },
                ["dapui_hover"] = { "dap" },
                -- Dbee
                sql = { "dbee", "buffer" },
                octo = { "lsp", "path", "snippets", "buffer", "emoji", "git" },
                -- Vimtex citation/label/package completion via omnifunc
                tex = { inherit_defaults = true, "omni" },
            },
            providers = {
                dbee = { name = "cmp-dbee", module = "blink.compat.source" },
                dap = { name = "dap", module = "blink.compat.source" },
                lsp = { min_keyword_length = 0, score_offset = 0 },
                path = { min_keyword_length = 0, opts = { show_hidden_files_by_default = true } },
                snippets = { min_keyword_length = 2 },
                buffer = { min_keyword_length = 1, max_items = 5 },
                emoji = {
                    module = "blink-emoji",
                    name = "Emoji",
                    score_offset = -3,
                    min_keyword_length = 1,
                },
                git = { module = "blink-cmp-git", name = "Git" },
            },
        },
        cmdline = {
            keymap = { preset = "inherit" },
            completion = { menu = { auto_show = true } },
        },
        keymap = {
            preset = "none",
            -- Scrolling
            ["<C-p>"] = { "select_prev", "fallback_to_mappings" },
            ["<C-n>"] = { "select_next", "fallback_to_mappings" },
            ["<up>"] = { "scroll_documentation_up", "fallback" },
            ["<down>"] = { "scroll_documentation_down", "fallback" },
            -- Actions
            ["<C-i>"] = { "accept", "fallback" },
            ["<C-e>"] = { "cancel" },
            -- Toggle info
            ["<C-o>"] = { "show", "show_documentation", "hide_documentation" },
            ["<C-s>"] = { "show_signature", "hide_signature", "fallback" },
            -- Snippet
            ["<Tab>"] = { "snippet_forward", "fallback" },
            ["<S-Tab>"] = { "snippet_backward", "fallback" },
        },
        fuzzy = { implementation = "prefer_rust_with_warning" },
        -- experimental signature help support
        signature = { enabled = true, window = { border = "rounded" } },
    })
end)

lib.on_event({ "InsertEnter", "CmdlineEnter" }, load)

-- Returned so plugins that depend on blink (opencode, dap, nvim-dbee) can do the full
-- blink setup before their own.
return load
