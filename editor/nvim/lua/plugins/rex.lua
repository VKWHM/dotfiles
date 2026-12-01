local rex_config = (vim.env.XDG_CONFIG_HOME or vim.env.HOME .. "/.config") .. "/rex"
local marker = rex_config .. "/whm-nvim-resume"
local scry_dir = rex_config .. "/nvim-scry"

return {
	{
		"jeffrom/nvim-osc7577",
		commit = "fed5752f1249723f73495e7fc36ae6feff011002",
		lazy = false,
		init = function()
			vim.g.osc7577 = { cmd = "nvim", dir = vim.fn.readfile(marker, "", 1)[1] }
		end,
		enabled = function()
			return vim.env.REX_BLOCK ~= nil
				and vim.env.OSC7577_TOKEN ~= nil
				and vim.fn.has("nvim-0.12") == 1
				and vim.fn.filereadable(marker) == 1
		end,
	},
	{
		dir = scry_dir,
		name = "rex-scry.nvim",
		cmd = { "RexScry", "RexScryClear" },
		enabled = vim.fn.isdirectory(scry_dir) == 1,
	},
}
