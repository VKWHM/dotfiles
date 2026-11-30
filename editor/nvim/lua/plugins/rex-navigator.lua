return {
	"baggiponte/rex-navigator.nvim",
	dir = (vim.env.XDG_CONFIG_HOME or (vim.env.HOME .. "/.config")) .. "/rex/plugins/rex-navigator",
	enabled = (vim.env.REX_BLOCK or "") ~= "" and vim.env.TMUX == nil,
	main = "rex-navigator",
	lazy = false,
	keys = { "<C-h>", "<C-j>", "<C-k>", "<C-l>" },
	config = function()
		-- The pinned navigator expects REX_SESSION. Rex accepts a block ID as its session selector.
		if (vim.env.REX_SESSION or "") == "" then
			vim.env.REX_SESSION = vim.env.REX_BLOCK
		end
		require("rex-navigator").setup()
	end,
}
