local M = {}
local leader = "cmd+;>"
local layout = "layout"
local directions = {
	{ "h", "left" },
	{ "j", "down" },
	{ "k", "up" },
	{ "l", "right" },
}

function M.fingers_key(profile)
	return profile.mac_keys and "shift+cmd+f" or "alt+f"
end

function M.setup(profile)
	if not profile.mac_keys then return end

	local items, occupied = {}, {}
	for _, binding in ipairs(rex.bindings()) do
		local key = binding.mode and binding.mode .. "/" .. binding.key or binding.key
		occupied[key] = binding.source
	end

	local function register(key, group, title, action, args)
		for bound, source in pairs(occupied) do
			assert(key ~= bound and key:sub(1, #bound + 1) ~= bound .. ">"
				and bound:sub(1, #key + 1) ~= key .. ">", key .. " conflicts with " .. bound .. " at " .. source)
		end
		rex.bind(key, action, args)
		occupied[key] = "whm.keymap"
		items[#items + 1] = title .. "    " .. key:gsub(">", " → ") .. "    " .. group
	end

	-- The plugin uses its configured trigger to cancel remote hint mode.
	items[#items + 1] = "Smart hints    " .. M.fingers_key(profile) .. "    Search"
	for _, direction in ipairs(directions) do
		local key, name = direction[1], direction[2]
		register("ctrl+cmd+" .. key, "Navigation", "Focus pane " .. name, "pane.focus", { direction = name })
	end
	local direct = {
		{ "cmd+[", "Previous pane", "pane.focus_previous" },
		{ "cmd+]", "Next pane", "pane.focus_next" },
		{ "shift+cmd+h", "Previous tab", "client.tab.previous" },
		{ "shift+cmd+l", "Next tab", "client.tab.next" },
		{ "shift+cmd+k", "Previous session", "session.previous" },
		{ "shift+cmd+j", "Next session", "session.next" },
		{ "alt+cmd+[", "Navigate back", "client.navigate.back" },
		{ "alt+cmd+]", "Navigate forward", "client.navigate.forward" },
		{ "cmd+k", "Select session", "session.switch" },
		{ "cmd+p", "Go to Anything", "pane.go_to" },
		{ "cmd+n", "New session", "session.new" },
		{ "cmd+t", "New tab", "client.tab.new" },
		{ "shift+cmd+n", "New window", "client.window.new" },
		{ "cmd+enter", "Split best fit", "pane.split.auto" },
		{ "cmd+d", "Split right", "pane.split.right" },
		{ "shift+cmd+d", "Split down", "pane.split.down" },
		{ "shift+cmd+enter", "Zoom or restore pane", "pane.zoom" },
		{ "alt+cmd+enter", "Float or dock pane", "pane.float" },
		{ "alt+cmd+m", "Minimize floating pane", "pane.minimize_floating" },
		{ "cmd+w", "Close focused pane", "pane.close" },
		{ "shift+cmd+t", "Undo close", "session.undo_close" },
		{ "cmd+f", "Find in pane", "client.find.open" },
		{ "cmd+g", "Next match", "client.find.next" },
		{ "shift+cmd+g", "Previous match", "client.find.previous" },
		{ "shift+cmd+c", "Copy mode", "pane.copy_mode.enter" },
		{ "alt+cmd+/", "Search output across panes", "whm_search_output" },
		{ "alt+cmd+r", "Recall command for editing", "whm_edit_command" },
		{ "alt+cmd+y", "Copy command output", "whm_copy_output" },
		{ "ctrl+cmd+i", "Insert file path", "pane.insert_path" },
		{ "cmd+y", "Quick Look", "client.quick_look" },
		{ "shift+cmd+p", "Command palette", "client.palette.toggle" },
		{ "alt+cmd+p", "Open project", "whm_project_open" },
		{ "alt+cmd+a", "View activity", "pane.view_activity" },
		{ "cmd+.", "Toggle activity sidebar", "client.sidebar.activity.toggle" },
		{ "cmd+/", "Toggle sidebar", "client.sidebar.toggle" },
	}
	for _, binding in ipairs(direct) do
		register(binding[1], "Direct", binding[2], binding[3])
	end
	for index = 1, 9 do
		register("cmd+[Digit" .. index .. "]", "Navigation", "Go to tab " .. index, "client.tab.goto", { index = index })
	end
	if profile.floats then
		register("alt+cmd+u", "Direct", "Open utility", "whm_utility_open")
	end

	local groups = {
		{ "p", "Pane", {
			{ "n", "Split best fit", "pane.split.auto" },
			{ "r", "Rename pane", "pane.rename" },
			{ "s", "Select pane", "pane.go_to" },
			{ "x", "Close focused pane", "pane.close" },
		} },
		{ "t", "Tab", {
			{ "n", "New tab", "client.tab.new" },
			{ "r", "Rename tab", "client.tab.rename" },
			{ "d", "Move tab to a new window", "client.tab.move_to_new_window" },
			{ "x", "Close tab", "client.tab.close" },
		} },
		{ "s", "Session", {
			{ "n", "New session", "session.new" },
			{ "r", "Rename session", "session.rename" },
			{ "s", "Select session", "session.switch" },
			{ "p", "Open project", "whm_project_open" },
		} },
		{ "w", "Window", {
			{ "n", "New window", "client.window.new" },
			{ "f", "Toggle full screen", "client.window.fullscreen.toggle" },
		} },
		{ "g", "Git", {
			{ "w", "Switch or create worktree", "worktree" },
		} },
		{ "f", "Find and files", {
			{ "d", "Go to Directory", "pane.go_to_directory" },
			{ "f", "Find in pane", "client.find.open" },
			{ "i", "Insert file path", "pane.insert_path" },
			{ "o", "Search output across panes", "whm_search_output" },
		} },
		{ "y", "Yank and history", {
			{ "h", "Command history", "whm_command_history" },
			{ "y", "Copy command", "whm_copy_command" },
			{ "o", "Copy command output", "whm_copy_output" },
			{ "e", "Recall command for editing", "whm_edit_command" },
			{ "x", "Export output", "whm_export_output" },
			{ "s", "Send to another pane", "whm_send_output" },
		} },
		{ "a", "Activity", {
			{ "a", "View activity", "pane.view_activity" },
			{ "m", "Mute or unmute tab", "client.tab.mute" },
			{ "u", "Mark as unread", "client.tab.unread", { unread = true } },
		} },
		{ "h", "Hosts", {
			{ "s", "Switch host", "client.host.switch" },
			{ "n", "New session on host", "session.new.on_host" },
			{ "f", "Forward port", "client.host.forward_port" },
		} },
		{ "c", "Configuration", {
			{ "s", "Settings", "client.settings" },
			{ "r", "Reload configuration", "client.config.reload" },
			{ "k", "Edit shortcuts", "client.shortcuts.edit" },
		} },
	}
	for _, group in ipairs(groups) do
		for _, binding in ipairs(group[3]) do
			register(leader .. group[1] .. ">" .. binding[1], group[2], binding[2], binding[3], binding[4])
		end
	end
	if profile.floats then
		register(leader .. "g>g", "Git", "Show Git", "whm_git_show")
		register(leader .. "u>o", "Utilities", "Open utility", "whm_utility_open")
		register(leader .. "u>s", "Utilities", "Show scratch shell", "whm_scratch_show")
	end
	register(leader .. "l", "Layout", "Enter layout mode", "client.mode.enter", { name = layout })

	rex.mode(layout, { exclusive = true })
	for _, direction in ipairs(directions) do
		local key, name = direction[1], direction[2]
		local args = { direction = name }
		register(layout .. "/" .. key, "Layout", "Focus pane " .. name, "pane.focus", args)
		register(layout .. "/shift+" .. key, "Layout", "Move pane " .. name, "pane.move." .. name)
		register(layout .. "/ctrl+" .. key, "Layout", "Resize pane " .. name, "pane.resize", args)
		register(layout .. "/alt+" .. key, "Layout", "Split pane " .. name, "pane.split", args)
	end
	for _, binding in ipairs({
		{ "b", "Balance panes", "pane.balance" },
		{ "z", "Zoom or restore pane", "pane.zoom" },
		{ "f", "Float or dock pane", "pane.float" },
		{ "m", "Minimize floating pane", "pane.minimize_floating" },
		{ "[", "Move tab backward", "client.tab.move.backward" },
		{ "]", "Move tab forward", "client.tab.move.forward" },
		{ "shift+[", "Move tab to previous session", "client.tab.move_to_previous_session" },
		{ "shift+]", "Move tab to next session", "client.tab.move_to_next_session" },
		{ "enter", "Finish layout mode", "client.mode.exit" },
		{ "esc", "Exit layout mode", "client.mode.exit" },
	}) do
		register(layout .. "/" .. binding[1], "Layout", binding[2], binding[3])
	end

	rex.action({
		name = "whm_keymap_show",
		title = "Rex Keybindings…",
		category = "Configuration",
		keywords = "shortcuts leader layout which-key reference",
		run = function()
			rex.ui.pick({ title = "Rex Keybindings", placeholder = "Filter by action, key or group", items = items })
		end,
	})
	register(leader .. "shift+/", "Configuration", "Show Rex Keybindings", "whm_keymap_show")
end

return M
