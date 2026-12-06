local context = require("whm.context")
local picker = require("whm.picker")
local profile = require("whm.profile")
local M = {}

local utilities = {
	{ id = "scratch", title = "Scratch Shell", subtitle = "Temporary commands", icon = "terminal", label = "Scratch" },
	{ id = "lazygit", title = "Lazygit", subtitle = "Git operations", icon = "branch", label = "Git", executable = "lazygit" },
	{ id = "yazi", title = "Yazi", subtitle = "File management", icon = "folder", executable = "yazi" },
	{ id = "btop", title = "Btop", subtitle = "Resource monitoring", icon = "server", executable = "btop" },
	{ id = "lazydocker", title = "Lazydocker", subtitle = "Container management", icon = "package", executable = "lazydocker" },
	{ id = "man", title = "Manual Pages", subtitle = "Command documentation", icon = "document", executable = "man" },
	{ id = "calculator", title = "Calculator", subtitle = "Quick calculations", icon = "code", executable = "bc" },
	{ id = "database", title = "Database Client", subtitle = "Interactive SQLite queries", icon = "database", executable = "sqlite3" },
}

local by_id = {}
for _, utility in ipairs(utilities) do
	by_id[utility.id] = utility
end

local function executables(entries, cwd)
	local names = {}
	for _, utility in ipairs(entries) do
		names[#names + 1] = utility.executable
	end
	if #names == 0 then return {} end

	-- Rex starts commands with the login shell's environment.
	local probe = [[/bin/sh -c '
		for name do
			path=$(command -v "$name") || continue
			if [ -f "$path" ] && [ -x "$path" ]; then printf "%s\n" "$name"; fi
		done
	' sh ]] .. table.concat(names, " ")
	local shell = os.getenv("SHELL") or "/bin/sh"
	local result, err = rex.exec({ shell, "-lc", probe }, { cwd = cwd, timeout = 3 })
	assert(result and result.ok, err or "Could not check utilities on the login shell's PATH")

	local available = {}
	for name in result.stdout:gmatch("[^\n]+") do
		available[name] = true
	end
	return available
end

local function set_state(layer_id, minimize)
	local result, err = rex.session.set_layer_state({
		layer_id = layer_id,
		state = minimize and "minimized" or "normal",
		focus = not minimize,
	})
	return assert(result, err)
end

local function focused_pane(ctx)
	local view, err = rex.session.view({})
	assert(view, err)
	for _, window in ipairs(view.windows or {}) do
		for _, layer in ipairs(window.layers or {}) do
			for _, block in ipairs(layer.blocks or {}) do
				if block.block_id == ctx.block_id then
					return window, layer, block
				end
			end
		end
	end
	error("Focus a terminal", 0)
end

local function remote_directory(ctx, cwd, checkout)
	if not checkout then return cwd end
	local directory = cwd
	while directory do
		local result, err = rex.block.call("com.superlogical.terminal", "list_dir", {
			block_id = ctx.block_id, path = directory, prefix = ".git", files = true,
		})
		assert(result and result.status == "ok", err or "Cannot inspect directory: " .. directory)
		for _, entry in ipairs(result.entries or {}) do
			if entry.name == ".git" then return directory end
		end
		if directory == "/" then break end
		directory = directory:match("^(.+)/[^/]+$") or "/"
	end
	return cwd
end

local function remote_environment(ctx)
	if not ctx.server then return nil end
	local appearance = os.getenv("WHM_APPEARANCE")
	if profile.mac_keys then
		local result = rex.exec({ "/usr/bin/defaults", "read", "-g", "AppleInterfaceStyle" }, { timeout = 2 })
		if result and not result.timed_out then appearance = result.ok and result.stdout:match("^Dark") and "Dark" or "Light" end
	end
	if appearance == "Light" or appearance == "Dark" then
		return { WHM_APPEARANCE = appearance }
	end
end

local function open(ctx, utility, cwd, page, checkout)
	local window, focused_layer, focused_block = focused_pane(ctx)
	local label = utility.label or utility.title

	if not page then
		local prefix = label .. " · "
		if focused_layer.kind == "floating" and (focused_block.label or ""):sub(1, #prefix) == prefix then
			return set_state(focused_layer.layer_id, true)
		end

		cwd = cwd or context.pane_cwd(ctx)
		if ctx.server then
			cwd = remote_directory(ctx, cwd, checkout)
		else
			cwd = (checkout and context.git_root(cwd)) or context.absolute(cwd)
		end
		local hash, err = rex.exec({ "git", "hash-object", "--stdin" }, { stdin = cwd, timeout = 2 })
		assert(hash and hash.ok, err or "Cannot identify the working directory")
		label = prefix .. hash.stdout:sub(1, 12)
		for _, layer in ipairs(window.layers or {}) do
			if layer.kind == "floating" then
				for _, block in ipairs(layer.blocks or {}) do
					if block.label == label then
						return set_state(layer.layer_id, false)
					end
				end
			end
		end
	else
		label = "Man · " .. page
	end

	local executable = utility.executable
	if not ctx.server then
		assert(not executable or executables({ utility }, cwd)[executable],
			(executable or "") .. " is missing from the Rex server's login shell PATH")
	end
	local command = executable and { executable, page } or nil
	local result, err = rex.session.new_layer({
		window_id = window.window_id,
		bounds = { 0.12, 0.1, 0.76, 0.8 },
		focus = true,
		layout = context.terminal(cwd, command, label, remote_environment(ctx)),
	})
	return assert(result, err)
end

local opening = {}

local function launch(ctx, utility, cwd, page, checkout)
	local session = assert(ctx.session_id, "Select a Rex session")
	assert(not opening[session], "A utility is already opening in this session")
	opening[session] = true
	local ok, result = pcall(open, ctx, utility, cwd, page, checkout)
	opening[session] = nil
	if not ok then error(result, 0) end
	return result
end

local function utility_items(ctx, cwd)
	local available = not ctx.server and executables(utilities, cwd)
	local items = {}
	for _, utility in ipairs(utilities) do
		local executable = utility.executable
		items[#items + 1] = {
			id = utility.id,
			title = utility.title,
			subtitle = utility.subtitle,
			icon = utility.icon,
			disabled = available and executable and not available[executable] or nil,
			detail = available and executable and not available[executable] and "Not installed" or nil,
		}
	end
	return items
end

function M.setup()
	rex.action({
		name = "whm_utility_open",
		title = "Open Utility…",
		category = "Project",
		keywords = "float shell lazygit yazi btop lazydocker man calculator sqlite",
		args = { utility = "string?", page = "string?" },
		run = function(ctx, args)
			local cwd = context.pane_cwd(ctx)
			local function open(choice, origin)
				local utility = assert(by_id[choice], "Unknown utility " .. choice)
				local page
				if choice == "man" then
					page = args.page or rex.ui.input({ title = "Manual Pages", placeholder = "Page name, e.g. git" })
					if not page then return end
					page = page:match("^%s*(.-)%s*$")
					if page == "" then return end
					assert(not page:find("%c") and page:sub(1, 1) ~= "-", "Enter a manual page name")
				end
				return launch(origin, utility, cwd, page)
			end
			if args.utility then return open(args.utility, ctx) end
			local home = os.getenv("HOME")
			local directory = home and cwd:sub(1, #home + 1) == home .. "/" and "~" .. cwd:sub(#home + 1) or cwd
			return picker.show(ctx, {
				title = "Open Utility", placeholder = "Search utilities…", layout = "compact",
				context = "  " .. directory, primary = "Open", items = utility_items(ctx, cwd), remember = "utility",
			}, open)
		end,
	})
	rex.action({
		name = "whm_git_show",
		title = "Show Git…",
		category = "Project",
		keywords = "lazygit review diff float",
		run = function(ctx) return launch(ctx, by_id.lazygit, nil, nil, true) end,
	})
	rex.action({
		name = "whm_scratch_show",
		title = "Show Scratch Shell…",
		category = "Project",
		keywords = "shell scratch float",
		run = function(ctx) return launch(ctx, by_id.scratch, nil, nil, true) end,
	})
end

return M
