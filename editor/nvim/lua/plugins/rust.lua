return {
	{
		"mrcjkb/rustaceanvim",
		opts = function(_, opts)
			opts = opts or {}
			opts.server = opts.server or {}
			opts.server.default_settings = opts.server.default_settings or {}

			opts.server.default_settings["rust-analyzer"] = vim.tbl_deep_extend(
				"force",
				opts.server.default_settings["rust-analyzer"] or {},
				{
					cargo = {
						allFeatures = true,
						loadOutDirsFromCheck = true,
						buildScripts = { enable = true },
					},
					checkOnSave = true,
					check = {
						command = "clippy",
						extraArgs = { "--no-deps" },
						allFeatures = true,
					},
					procMacro = {
						enable = true,
						ignored = {
							["async-trait"] = { "async_trait" },
							["napi-derive"] = { "napi" },
							["async-recursion"] = { "async_recursion" },
						},
					},
					inlayHints = {
						bindingModeHints = { enable = false },
						chainingHints = { enable = true },
						closingBraceHints = { enable = true, minLines = 25 },
						closureReturnTypeHints = { enable = "never" },
						lifetimeElisionHints = { enable = "never" },
						maxLength = 25,
						parameterHints = { enable = true },
						renderColons = true,
						typeHints = {
							enable = true,
							hideClosureInitialization = false,
							hideNamedConstructor = false,
						},
					},
				}
			)

			-- Ensure codelldb DAP adapter uses verified Mason installation paths
			local has_mason, mason_registry = pcall(require, "mason-registry")
			if has_mason and mason_registry.is_installed("codelldb") then
				local codelldb = mason_registry.get_package("codelldb")
				local extension_path = codelldb:get_install_path() .. "/extension/"
				local codelldb_path = extension_path .. "adapter/codelldb"
				local liblldb_path = extension_path .. "lldb/lib/liblldb" .. (vim.fn.has("mac") == 1 and ".dylib" or ".so")

				-- On macOS, codelldb requires Apple's debugserver to attach/launch processes
				if vim.fn.has("mac") == 1 and not vim.env.LLDB_DEBUGSERVER_PATH then
					local clt_debugserver = "/Library/Developer/CommandLineTools/Library/PrivateFrameworks/LLDB.framework/Versions/A/Resources/debugserver"
					local xcode_debugserver = "/Applications/Xcode.app/Contents/SharedFrameworks/LLDB.framework/Versions/A/Resources/debugserver"
					if vim.uv.fs_stat(clt_debugserver) then
						vim.env.LLDB_DEBUGSERVER_PATH = clt_debugserver
					elseif vim.uv.fs_stat(xcode_debugserver) then
						vim.env.LLDB_DEBUGSERVER_PATH = xcode_debugserver
					end
				end

				opts.dap = {
					adapter = require("rustaceanvim.config").get_codelldb_adapter(codelldb_path, liblldb_path),
					configuration = {
						type = "codelldb",
						request = "launch",
						name = "Rust debug client",
						stopOnEntry = true,
						sourceLanguages = { "rust" },
					},
				}
			end

			return opts
		end,
	},
	{
		"saecki/crates.nvim",
		opts = {
			completion = {
				crates = { enabled = true, max_results = 8, min_chars = 3 },
			},
			lsp = {
				enabled = true,
				actions = true,
				completion = true,
				hover = true,
			},
		},
		keys = {
			{
				"<leader>Ct",
				function()
					require("crates").toggle()
				end,
				ft = "toml",
				desc = "Crates Toggle",
			},
			{
				"<leader>Cr",
				function()
					require("crates").reload()
				end,
				ft = "toml",
				desc = "Crates Reload",
			},
			{
				"<leader>Cv",
				function()
					require("crates").show_versions_popup()
				end,
				ft = "toml",
				desc = "Crates Versions",
			},
			{
				"<leader>Cf",
				function()
					require("crates").show_features_popup()
				end,
				ft = "toml",
				desc = "Crates Features",
			},
			{
				"<leader>Cd",
				function()
					require("crates").show_dependencies_popup()
				end,
				ft = "toml",
				desc = "Crates Dependencies",
			},
			{
				"<leader>Cu",
				function()
					require("crates").upgrade_crate()
				end,
				ft = "toml",
				desc = "Crates Upgrade",
			},
			{
				"<leader>CU",
				function()
					require("crates").upgrade_all_crates()
				end,
				ft = "toml",
				desc = "Crates Upgrade All",
			},
		},
	},
}
