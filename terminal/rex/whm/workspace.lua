local context = require("whm.context")
local picker = require("whm.picker")
local M = {}

local function projects(roots)
	local items = { { id = "path", title = "Enter an absolute path…", preview = "Open a directory outside the configured project roots." } }
	local seen = {}

	for _, root in ipairs(roots) do
		local result = rex.exec({
			"find", root, "-mindepth", "2", "-maxdepth", "2", "-name", ".git", "-print0",
		}, { timeout = 2 })
		for path in (result and result.stdout or ""):gmatch("([^%z]+)/%.git%z") do
			if not path:find("%c") and not seen[path] then
				seen[path] = true
				items[#items + 1] = { id = path, title = path:match("[^/]+$"), subtitle = path, preview_dir = path }
			end
		end
	end
	table.sort(items, function(a, b)
		if b.id == "path" then return false end
		return a.id == "path" or a.id < b.id
	end)

	return items
end

function M.setup(profile)
	local worktrees = require("plugins.rex-worktrunk").setup({
		picker = "native",
		group = "session",
		layout = function(_, path)
			return rex.layout.horizontal(0.65,
				context.terminal(path, { "nvim" }, "Editor"),
				context.terminal(path, nil, "Shell"))
		end,
	})

	for _, host in ipairs(profile.hosts) do
		rex.host(host)
	end

	rex.action({
		name = "whm_project_open",
		title = "Open Project…",
		category = "Project",
		keywords = "checkout repository directory session",
		args = { path = "string?" },
		run = function(ctx, args)
			context.local_host(ctx)
			local function open(path, origin)
				if path == "path" then
					path = rex.ui.input({ title = "Open directory", placeholder = "/absolute/path" })
				end
				if not path or path == "" then return end
				path = context.absolute(path)
				return worktrees.go(origin, context.git_root(path) or path)
			end
			if args.path then return open(args.path, ctx) end
			return picker.show(ctx, {
				title = "Open Project", placeholder = "Search projects…", layout = "browser",
				primary = "Open", items = projects(profile.roots),
			}, open)
		end,
	})
end

return M
