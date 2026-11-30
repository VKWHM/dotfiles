vim.opt_local.tabstop = 4
vim.opt_local.shiftwidth = 4
vim.opt_local.softtabstop = 4
vim.opt_local.expandtab = true

local map = vim.keymap.set
local buf = vim.api.nvim_get_current_buf()

-- Which-key group for Rust buffer
local ok_wk, wk = pcall(require, "which-key")
if ok_wk then
	wk.add({
		{ "<leader>R", group = "Rust", icon = { icon = "󱘗 ", color = "orange" }, buffer = buf },
	})
end

-- Rust specific actions under <leader>R
map("n", "<leader>Rr", function() vim.cmd.RustLsp("runnables") end, { buffer = buf, desc = "Rust Runnables" })
map("n", "<leader>Rd", function() vim.cmd.RustLsp("debuggables") end, { buffer = buf, desc = "Rust Debuggables" })
map("n", "<leader>Rt", function() vim.cmd.RustLsp("testables") end, { buffer = buf, desc = "Rust Testables" })
map("n", "<leader>Re", function() vim.cmd.RustLsp("expandMacro") end, { buffer = buf, desc = "Rust Expand Macro" })
map("n", "<leader>Rc", function() vim.cmd.RustLsp("openCargo") end, { buffer = buf, desc = "Rust Open Cargo.toml" })
map("n", "<leader>Rp", function() vim.cmd.RustLsp("parentModule") end, { buffer = buf, desc = "Rust Parent Module" })
map("n", "<leader>Ro", function() vim.cmd.RustLsp("externalDocs") end, { buffer = buf, desc = "Rust Open Docs" })
map("n", "<leader>Rx", function() vim.cmd.RustLsp("explainError") end, { buffer = buf, desc = "Rust Explain Error" })
map("n", "<leader>Ra", function() vim.cmd.RustLsp("codeAction") end, { buffer = buf, desc = "Rust Code Actions" })

-- Hover actions
map("n", "K", function() vim.cmd.RustLsp({ "hover", "actions" }) end, { buffer = buf, silent = true, desc = "Rust Hover Actions" })

-- Format only injected SQL queries without touching Rust code
map("n", "<leader>Rq", function()
	require("conform").format({ formatters = { "injected" }, timeout_ms = 5000 })
end, { buffer = buf, desc = "Rust Format Injected SQL" })

vim.api.nvim_buf_create_user_command(buf, "FormatSql", function()
	require("conform").format({ formatters = { "injected" }, timeout_ms = 5000 })
end, { desc = "Format injected SQL queries" })

-- Prevent rust-analyzer semantic tokens from overriding injected language highlights (e.g. SQLx)
vim.api.nvim_set_hl(0, "@lsp.type.string.rust", {})
