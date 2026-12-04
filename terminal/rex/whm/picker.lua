local M = {}
local pending = {}
M.bounds = { 0.035, 0.045, 0.93, 0.91 }
local label_prefix = "Picker · "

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
	local layers = {}
	for _, window in ipairs(view and view.windows or {}) do
		for _, layer in ipairs(window.layers or {}) do
			layers[layer.layer_id] = true
			for _, block in ipairs(layer.blocks or {}) do
				if block.block_id == ctx.block_id then window_id = window.window_id end
			end
		end
	end
	return window_id, layers, err
end

function M.show(ctx, options, accept)
	assert(options.items and #options.items > 0, "No items to pick")
	local profile = assert(M.profile)
	local function native()
		local items = {}
		for index, item in ipairs(options.items) do
			if index > 2000 then break end
			items[index] = type(item) == "string" and item or {
				id = item.id, title = item.title, subtitle = item.subtitle,
				detail = item.detail, icon = item.icon, selected = item.selected,
			}
		end
		local choice = rex.ui.pick({
			title = options.title, placeholder = options.placeholder, value = options.value,
			items = items, multiple = options.multiple,
		})
		if choice == nil then return end
		local text
		if options.prompt then
			if options.multiple and #choice == 0 then return end
			text = rex.ui.input(options.prompt)
			if text == nil then return end
		end
		return accept(choice, ctx, text)
	end
	if profile.picker_native or not ctx.session_id or not ctx.block_id or ctx.server then return native() end

	local window_id, layers, err = find_window(ctx)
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
		fzf = profile.picker_fzf,
		session = ctx.session_id,
		block = ctx.block_id,
		client = (ctx.origin == "key" or ctx.origin == "palette") and ctx.client_id or nil,
		server = endpoint,
	}
	local raw = run(profile, "stage", assert(rex.json.encode(request)))
	local staged = raw and rex.json.decode(raw)
	if not staged then
		pending[ctx.session_id] = nil
		return native()
	end
	slot.path, slot.token = staged.path, staged.token
	local layer, layer_error = rex.session.new_layer({
		window_id = window_id,
		bounds = M.bounds,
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
		error(layer_error, 0)
	end
	slot.layer_id = layer.layer_id
	return layer
end

function M.setup(profile)
	M.profile = profile
	rex.action({
		name = "whm_picker_complete",
		title = "Complete Floating Picker",
		category = "Picker",
		args = { token = "string", indices = "string", text = "string?" },
		run = function(ctx, args)
			local slot = pending[ctx.session_id]
			assert(slot and slot.token == args.token and slot.block == ctx.block_id, "This picker has closed")
			pending[ctx.session_id] = nil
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
				ids[#ids + 1] = type(item) == "string" and item or item.id
			end
			assert(not slot.options.prompt or args.text ~= nil, "Missing picker input")
			local result = slot.accept(slot.options.multiple and ids or ids[1], ctx, args.text)
			if slot.layer_id then rex.session.close_layer({ layer_id = slot.layer_id }) end
			return result
		end,
	})
end

return M
