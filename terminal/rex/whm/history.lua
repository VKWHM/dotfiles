local context = require("whm.context")
local picker = require("whm.picker")
local M = {}
local terminal = "com.superlogical.terminal"
local capture_limit = 1024 * 1024
local chunk_size = 256 * 1024
local insert_limit = 16 * 1024

local function block_call(block_id, method, options)
	options = options or {}
	options.block_id = block_id
	local result, err = rex.block.call(terminal, method, options)
	return assert(result, err)
end

local function capture(block_id, format)
	local result = block_call(block_id, "format", {
		format = format,
		trim = format == "text",
		unwrap = true,
		max_bytes = chunk_size,
	})
	if not result.id then return result.content end

	local truncated = result.total and result.total > capture_limit
	local offset = truncated and result.total - capture_limit or #result.content
	local parts = truncated and {} or { result.content }
	while true do
		local part = block_call(block_id, "blob_read", { id = result.id, offset = offset, max_bytes = chunk_size })
		parts[#parts + 1] = part.data
		if part.eof then break end
		assert(#part.data > 0, "Rex returned an incomplete terminal capture")
		offset = offset + #part.data
	end
	local text = table.concat(parts)
	if truncated and format == "text" then
		local newline = text:find("\n", 1, true)
		if newline then text = text:sub(newline + 1) end
	end
	return text
end

local function run(argv, text, cwd)
	local result, err = rex.exec(argv, { stdin = text, cwd = cwd, timeout = 5 })
	local message = result and result.stderr:match("^%s*(%S.-)%s*$")
	assert(result and result.ok, err or message or "Command failed")
	return result.stdout
end

local function parse_capture(profile, block_id, option)
	local result, err = rex.json.decode(run({ profile.python, profile.command_output, option }, capture(block_id, "html")))
	return assert(result, err)
end

local function preview(value)
	value = value:gsub("[%c%s]+", " "):gsub("^ ", ""):gsub(" $", "")
	local count = 0
	for index in value:gmatch("()[%z\1-\127\194-\244]") do
		count = count + 1
		if count > 140 then return value:sub(1, index - 1) .. "…" end
	end
	return value
end

local function pick_command(profile, ctx, action)
	context.local_host(ctx)
	assert(ctx.block_id, "Focus a Rex terminal")
	local records = parse_capture(profile, ctx.block_id)

	local items = {}
	for index = #records, 1, -1 do
		local record = records[index]
		if (action.kind ~= "output" and record.command) or (action.kind ~= "command" and record.output ~= "") then
			items[#items + 1] = {
				id = tostring(index),
				title = record.command and preview(record.command) or "Long command",
				subtitle = preview(record.output),
				icon = "terminal",
				preview = "Command\n" .. (record.command or "Command text unavailable")
					.. "\n\nOutput\n" .. (record.output ~= "" and record.output or "No output"),
			}
			if #items == 200 then break end
		end
	end
	assert(#items > 0, "No matching completed commands in this pane. Open a new Zsh pane and run a command.")
	local function choose(origin, cursor)
		return picker.show(origin, {
			title = action.title, placeholder = "Filter commands", layout = "inspector",
			primary = action.primary or action.title:match("^%S+"), alternative = action.alternative and "Actions",
			secondary = action.edit and "Edit",
			items = items, cursor = cursor,
		}, function(selection, selected_origin, _, key)
			local record = records[tonumber(selection)]
			if key == "ctrl-o" then
				return action.alternative(selected_origin, record, function(back_origin)
					return choose(back_origin, selection)
				end)
			end
			if key == "alt-enter" then return action.edit(selected_origin, record) end
			return action.apply(selected_origin, record)
		end)
	end
	return choose(ctx)
end

local function clipboard(profile, text)
	if profile.mac_keys then
		run({ "/usr/bin/pbcopy" }, text)
	elseif os.getenv("WAYLAND_DISPLAY") then
		run({ "wl-copy" }, text)
	elseif os.getenv("DISPLAY") then
		run({ "xclip", "-selection", "clipboard", "-in" }, text)
	else
		error("No clipboard available on this Rex server", 0)
	end
end

local function insert(block_id, text)
	assert(#text <= insert_limit and not text:find("[%z\1-\8\11-\31\127]"),
		"Use Copy or Export for long text or text containing control characters")
	local captured = capture(block_id, "html")
	local process = block_call(block_id, "process")
	local foreground = process.foreground or process.child or {}
	assert(foreground.name == "zsh", "Focus an idle Zsh prompt with the Rex history integration")
	local marker = "https://whm.invalid/rex-history/"
	local pid = tostring(foreground.pid)
	assert(captured:find(marker .. "ready/" .. pid .. '"', 1, true)
		or captured:find(marker .. "end/" .. pid .. "_", 1, true)
		or captured:find(marker .. "start/" .. pid .. "_", 1, true),
		"Open a new Zsh pane to load the Rex history integration")
	local modes = block_call(block_id, "modes")
	for _, mode in ipairs(modes.modes or {}) do
		if mode.number == 2004 and mode.set then
			-- The ZLE widget decodes the payload inside the editor. Only hex reaches the PTY.
			local encoded = text:gsub(".", function(byte) return ("%02x"):format(byte:byte()) end)
			return block_call(block_id, "write", { data = "\27[987~" .. encoded .. "\27[201~" })
		end
	end
	error("Focus an idle Zsh prompt with bracketed paste enabled", 0)
end

local function terminal_items(ctx, exclude_origin)
	local view, err = rex.session.view({})
	assert(view, err)
	local items = {}
	for tab, window in ipairs(view.windows or {}) do
		for _, layer in ipairs(window.layers or {}) do
			for _, block in ipairs(layer.blocks or {}) do
				if block.flavor == "com.superlogical.terminal.shell" and not picker.is_picker(block)
					and (not exclude_origin or block.block_id ~= ctx.block_id) then
					items[#items + 1] = {
						id = block.block_id,
						title = block.label or block.title or "Terminal",
						subtitle = window.label or ("Tab " .. tab),
						icon = "terminal",
						selected = not exclude_origin and block.block_id == ctx.block_id,
						preview_block = block.block_id,
					}
				end
			end
		end
	end
	assert(#items > 0, exclude_origin and "Open another terminal in this session" or "No terminals in this session")
	return items
end

local function search_selected(profile, ctx, panes, selected, query, back)
	if #selected == 0 or not query or query == "" then return end
	assert(#selected <= 16, "Select up to 16 terminals per search")
	query = query:lower()

	local by_id = {}
	for _, item in ipairs(panes) do by_id[item.id] = item end
	local items, lines = {}, {}
	for _, id in ipairs(selected) do
		local text = parse_capture(profile, id, "--search").output or capture(id, "text")
		local found, pane_lines = {}, {}
		for line in (text .. "\n"):gmatch("(.-)\n") do
			pane_lines[#pane_lines + 1] = line
			if line:lower():find(query, 1, true) then found[#found + 1] = #pane_lines end
		end
		local pane = by_id[id]
		for index = #found, math.max(1, #found - 9), -1 do
			local number = found[index]
			local line = pane_lines[number]
			local surrounding = {}
			for row = math.max(1, number - 3), math.min(#pane_lines, number + 3) do
				surrounding[#surrounding + 1] = (row == number and "› " or "  ") .. pane_lines[row]
			end
			lines[#lines + 1] = line
			items[#items + 1] = {
				id = tostring(#lines),
				title = preview(line),
				subtitle = pane.subtitle .. " · " .. pane.title,
				icon = "terminal",
				preview = table.concat(surrounding, "\n"),
			}
		end
	end
	if #items == 0 then return back(ctx, "No matches") end
	return picker.show(ctx, {
		title = "Output Matches", placeholder = "Filter matches", layout = "inspector",
		primary = "Copy", context = "3/3 Results", items = items, back = back,
	}, function(choice)
		clipboard(profile, lines[tonumber(choice)])
	end)
end

local function search(profile, ctx)
	context.local_host(ctx)
	local function pick_panes(origin, marked, value, status)
		local panes = terminal_items(origin, false)
		local selected = {}
		for _, id in ipairs(marked or {}) do selected[id] = true end
		if marked then
			for _, pane in ipairs(panes) do pane.selected = selected[pane.id] or false end
		end
		return picker.show(origin, {
			title = "Search Output", placeholder = "Filter terminals", layout = "browser",
			items = panes, multiple = true, context = "1/3 Panes", resume_prompt = marked ~= nil,
			prompt = {
				title = "Search Output", placeholder = "Text to find", confirm = "Search",
				context = "2/3 Search" .. (status and " · " .. status or ""),
				value = value, back = true, count_panes = true,
			},
		}, function(ids, selected_origin, query)
			return search_selected(profile, selected_origin, panes, ids, query, function(back_origin, message)
				return pick_panes(back_origin, ids, query, message)
			end)
		end)
	end
	return pick_panes(ctx)
end

function M.setup(profile)
	local actions = {
		{ id = "copy_command", key = "y", title = "Copy Command…", kind = "command", apply = function(_, record)
			clipboard(profile, record.command)
		end },
		{ id = "edit_command", key = "e", title = "Edit Command…", kind = "command", apply = function(ctx, record)
			insert(ctx.block_id, record.command)
		end },
		{ id = "copy_output", key = "o", title = "Copy Output…", kind = "output", apply = function(_, record)
			clipboard(profile, record.output)
		end },
		{ id = "export_output", key = "x", title = "Export Output…", kind = "output", apply = function(ctx, record)
			return picker.show(ctx, { title = "Export Output", layout = "compact", preview = "visible", primary = "Continue", items = {
				{ id = "txt", title = "Plain text", preview = record.output },
				{ id = "html", title = "HTML", subtitle = "Keep terminal styling", preview = record.html },
			} }, function(format, origin)
				local cwd = context.cwd(origin)
				local path = rex.ui.input({ title = "Save Output", value = cwd:gsub("/$", "") .. "/command-output." .. format })
				if path and path ~= "" then
					run({ profile.python, profile.command_output, "--export", path },
						format == "html" and record.html or record.output, cwd)
				end
			end)
		end },
		{ id = "send_output", key = "s", title = "Send to Another Pane…", apply = function(ctx, record)
			local items = {}
			if record.output ~= "" then items[#items + 1] = { id = "output", title = "Command Output", preview = record.output } end
			if record.command then items[#items + 1] = { id = "command", title = "Shell Command", preview = record.command } end
			return picker.show(ctx, { title = "Text to Send", layout = "compact", preview = "visible", items = items }, function(choice, origin)
				return picker.show(origin, { title = "Send Text to Pane", layout = "browser", primary = "Send", items = terminal_items(origin, true) }, function(target)
					insert(target, record[choice])
				end)
			end)
		end },
	}
	local by_id = {}
	for _, action in ipairs(actions) do
		by_id[action.id] = action
		rex.action({
			name = "whm_" .. action.id,
			title = action.title,
			category = "Terminal History",
			run = function(ctx) return pick_command(profile, ctx, action) end,
		})
	end
	rex.action({
		name = "whm_command_history",
		title = "Command History…",
		category = "Terminal History",
		run = function(ctx)
			return pick_command(profile, ctx, {
				title = "Command History", primary = "Copy Command", kind = "command",
				apply = by_id.copy_command.apply,
				edit = by_id.edit_command.apply,
				alternative = function(origin, record, back)
					local items, available = {}, {}
					for _, action in ipairs(actions) do
						if action.kind ~= "output" or record.output ~= "" then
							items[#items + 1] = { id = action.id, title = action.title, key = action.key }
							available[action.id] = action
						end
					end
					return picker.show(origin, {
						title = "Command Actions", layout = "compact", menu = true,
						context = preview(record.command), items = items, back = back,
					}, function(id, selected_origin) return available[id].apply(selected_origin, record) end)
				end,
			})
		end,
	})
	rex.action({
		name = "whm_search_output",
		title = "Search Output Across Panes…",
		category = "Terminal History",
		run = function(ctx) search(profile, ctx) end,
	})
end

return M
