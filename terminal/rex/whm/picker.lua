local M = {}
local pending = {}
local retiring = {}
local last_choice = {}
local label_prefix = "Picker · "
local layouts = {
	compact = { width = 0.52, height = 0.43, columns = 54, rows = 0 },
	browser = { width = 0.80, height = 0.72, columns = 76, rows = 20 },
	inspector = { width = 0.93, height = 0.88, columns = 84, rows = 24 },
}

local function geometry(ctx, layout, count, whole_pane)
	local preset = assert(layouts[layout], "Unknown picker layout")
	local width, height = preset.width, preset.height
	local columns
	if whole_pane then
		local size = rex.block.call("com.superlogical.terminal", "size", { block_id = ctx.block_id })
		if size and (size.columns or 0) > 0 and (size.rows or 0) > 0 then
			local rows = layout == "compact" and math.min(count, 10) + 7 or preset.rows
			width = math.min(0.96, math.max(width, preset.columns / size.columns))
			height = math.min(0.96, math.max(height, rows / size.rows))
			columns = math.floor(width * size.columns)
		end
	end
	return { (1 - width) / 2, (1 - height) / 2, width, height }, columns
end

function M.is_picker(block)
	return (block.label or ""):sub(1, #label_prefix) == label_prefix
end

local function run(profile, operation, input)
	local result = rex.exec({ profile.python, profile.picker_script, operation }, { stdin = input, timeout = 4 })
	return result and result.ok and result.stdout or nil
end

local function find_window(ctx)
	local view, err = rex.session.view({})
	local window_id
	local whole_pane
	local layers = {}
	for _, window in ipairs(view and view.windows or {}) do
		for _, layer in ipairs(window.layers or {}) do
			layers[layer.layer_id] = true
			for _, block in ipairs(layer.blocks or {}) do
				if block.block_id == ctx.block_id then
					window_id = window.window_id
					whole_pane = layer.kind == "tiled" and #layer.blocks == 1
				end
			end
		end
	end
	return window_id, layers, err, whole_pane
end

function M.show(ctx, options, accept)
	assert(options.items and #options.items > 0, "No items to pick")
	local profile = assert(M.profile)
	local function native()
		local items = {}
		for index, item in ipairs(options.items) do
			if index > 2000 then break end
			if type(item) == "string" then
				items[#items + 1] = item
			elseif not item.disabled then
				items[#items + 1] = {
					id = item.id, title = item.title, subtitle = item.subtitle,
					detail = item.detail, icon = item.icon, selected = item.selected,
				}
			end
		end
		local choice = rex.ui.pick({
			title = options.title, placeholder = options.placeholder, value = options.value,
			items = items, multiple = options.multiple,
		})
		if choice == nil then return end
		local text
		if options.prompt then
			if options.multiple and #choice == 0 then return end
			text = rex.ui.input({
				title = options.prompt.title, placeholder = options.prompt.placeholder,
				value = options.prompt.value, confirm = options.prompt.confirm,
			})
			if text == nil then return end
		end
		return accept(choice, ctx, text)
	end
	if profile.picker_native or not ctx.session_id or not ctx.block_id or ctx.server then return native() end

	local window_id, layers, err, whole_pane = find_window(ctx)
	if not window_id then
		if err then error(err, 0) end
		return native()
	end
	local previous = pending[ctx.session_id]
	assert(not previous or (previous.layer_id and not layers[previous.layer_id]),
		"Close the open picker before starting another")
	local slot = { block = ctx.block_id, accept = accept, options = options }
	pending[ctx.session_id] = slot
	if previous and previous.path then run(profile, "discard", previous.path) end

	local status = rex.call("server.status", {})
	local endpoint
	for _, listener in ipairs(status and status.listeners or {}) do
		if listener.transport == "unix" then
			endpoint = listener.endpoint
			break
		end
	end
	local request = {
		title = options.title,
		placeholder = options.placeholder,
		value = options.value,
		items = options.items,
		multiple = options.multiple,
		prompt = options.prompt,
		resume_prompt = options.resume_prompt,
		layout = options.layout or "browser",
		preview = options.preview,
		context = options.context,
		primary = options.primary,
		alternative = options.alternative,
		secondary = options.secondary,
		menu = options.menu,
		back = options.back ~= nil,
		cursor = options.cursor or (options.remember and last_choice[options.remember] or nil),
		appearance = profile.picker_appearance,
		palettes = profile.picker_palettes,
		fzf = profile.picker_fzf,
		session = ctx.session_id,
		block = ctx.block_id,
		client = (ctx.origin == "key" or ctx.origin == "palette") and ctx.client_id or nil,
		server = endpoint,
	}
	local bounds, columns = geometry(ctx, request.layout, #options.items, whole_pane)
	request.columns = columns
	local raw = run(profile, "stage", assert(rex.json.encode(request)))
	local staged = raw and rex.json.decode(raw)
	if not staged then
		pending[ctx.session_id] = nil
		return native()
	end
	slot.path, slot.token = staged.path, staged.token
	local old = retiring[ctx.session_id]
	if old and layers[old] then rex.session.set_layer_state({ layer_id = old, state = "minimized" }) end
	local layer, layer_error = rex.session.new_layer({
		window_id = window_id,
		bounds = bounds,
		focus = true,
		layout = {
			block = {
				flavor = "com.superlogical.terminal.shell",
				label = label_prefix .. options.title,
				options = {
					shell = "none",
					command = { profile.python, profile.picker_script, "show", slot.path },
					exit = { on_completion = true },
				},
			},
		},
	})
	if not layer then
		pending[ctx.session_id] = nil
		run(profile, "discard", slot.path)
		if old and layers[old] then rex.session.set_layer_state({ layer_id = old, state = "normal", focus = true }) end
		error(layer_error, 0)
	end
	slot.layer_id = layer.layer_id
	return layer
end

local function handoff(slot, ctx, callback, ...)
	retiring[ctx.session_id] = slot.layer_id
	local result = callback(...)
	retiring[ctx.session_id] = nil
	if slot.layer_id then rex.session.close_layer({ layer_id = slot.layer_id }) end
	return result
end

function M.setup(profile)
	M.profile = profile
	rex.action({
		name = "whm_picker_complete",
		title = "Complete Floating Picker",
		category = "Picker",
		args = { token = "string", indices = "string", text = "string?", key = "string?" },
		run = function(ctx, args)
			local slot = pending[ctx.session_id]
			assert(slot and slot.token == args.token and slot.block == ctx.block_id, "This picker has closed")
			pending[ctx.session_id] = nil
			if args.key == "esc" and slot.options.back then
				return handoff(slot, ctx, slot.options.back, ctx)
			end
			if args.indices == "" then
				if slot.layer_id then rex.session.close_layer({ layer_id = slot.layer_id }) end
				return
			end

			local picked, seen = {}, {}
			for index in args.indices:gmatch("[^,]+") do
				local number = assert(tonumber(index), "Invalid picker selection")
				assert(slot.options.items[number] and not seen[number], "Invalid picker selection")
				seen[number] = true
				picked[#picked + 1] = number
			end
			assert(#picked > 0 and (slot.options.multiple or #picked == 1), "Invalid picker selection")
			table.sort(picked)
			local ids = {}
			for _, index in ipairs(picked) do
				local item = slot.options.items[index]
				assert(type(item) == "string" or not item.disabled, "This option is unavailable")
				ids[#ids + 1] = type(item) == "string" and item or item.id
			end
			assert(not slot.options.prompt or args.text ~= nil, "Missing picker input")
			if slot.options.remember then last_choice[slot.options.remember] = ids[1] end
			return handoff(slot, ctx, slot.accept, slot.options.multiple and ids or ids[1], ctx, args.text, args.key)
		end,
	})
end

return M
