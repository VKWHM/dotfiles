return {
	{
		"mason-org/mason-lspconfig.nvim",
		opts = {
			ensure_installed = {
				"lemminx",
				"yamlls",
				"vtsls",
				"eslint",
			},
		},
	},
	{
		"mason-org/mason.nvim",
		opts = function(_, opts)
			opts.ensure_installed = opts.ensure_installed or {}
			vim.list_extend(opts.ensure_installed, { "js-debug-adapter", "codelldb", "sleek" })
		end,
	},
}
