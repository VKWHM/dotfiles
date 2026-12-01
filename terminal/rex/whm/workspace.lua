local context = require("whm.context")
local M = {}

local function project_picker(roots)
	local items = { { id = "path", title = "Enter an absolute path…" } }
	local seen = {}

	for _, root in ipairs(roots) do
		local result = rex.exec({
			"find", root, "-mindepth", "2", "-maxdepth", "2", "-name", ".git", "-print0",
		}, { timeout = 2 })
		for path in (result and result.stdout or ""):gmatch("([^%z]+)/%.git%z") do
			if not path:find("%c") and not seen[path] and #items < 100 then
				seen[path] = true
				items[#items + 1] = { id = path, title = path:match("[^/]+$"), subtitle = path }
			end
		end
	end
	table.sort(items, function(a, b)
		if b.id == "path" then return false end
		return a.id == "path" or a.id < b.id
	end)

	local choice = rex.ui.pick({ title = "Open Project", items = items })
	if choice == "path" then
		return rex.ui.input({ title = "Open directory", placeholder = "/absolute/path" })
	end
	return choice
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
			local path = args.path or project_picker(profile.roots)
			if not path or path == "" then return end
			path = context.absolute(path)
			return worktrees.go(ctx, context.git_root(path) or path)
		end,
	})
end

return M
