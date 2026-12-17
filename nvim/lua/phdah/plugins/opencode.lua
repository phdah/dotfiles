local lib = require("phdah.plugins.lib")

local load = lib.once(function()
    require("phdah.plugins.blink")()
    lib.load({ "plenary.nvim" })
    -- Loaded from the local fork checkout rather than vim.pack, same as nvim-dbee.
    vim.opt.rtp:prepend(vim.fn.expand("~/repos/privat/opencode.nvim"))
    require("opencode").setup({
        opencode_executable = vim.env.OPENCODE_V2 == "1" and "opencode2" or "opencode",
        default_mode = "orchestrator",
        lock_session_to_directory = true,
        keymap_prefix = "<leader>a",
        quick_chat = { default_agent = "build" },
        keymap = {
            input_window = {
                ["<S-cr>"] = false,
                ["<cr>"] = { "submit_input_prompt", mode = { "n", "i" } },
                ["~"] = false,
                ["<M-v>"] = { "paste_image", mode = { "i", "n" } }, -- Paste image from clipboard as attachment
            },
            output_window = {
                ["gj"] = { "next_user_message" },
                ["gk"] = { "prev_user_message" },
            },
        },
    })
end)

lib.on_command("Opencode", load)
vim.keymap.set("n", "<leader>ag", function()
    load()
    require("opencode.api").toggle()
end, { desc = "Opencode To(g)gle", silent = true })
vim.keymap.set("v", "<leader>aD", function()
    lib.exit_visual()
    load()
    vim.cmd(
        [['<,'>Opencode quick_chat "Add docstring(s) to the following code, use numpy style if python and possible, otherwise google style."]]
    )
end, { desc = "Opencode (a) (d)ocstring", silent = true })
