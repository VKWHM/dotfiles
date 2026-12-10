local M = {}

function M.find(ctx)
	local view, err = rex.session.view({})
	local window_id, whole_pane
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

function M.open(ctx, options)
	assert(ctx.block_id, "Focus a terminal")
	assert(options.command and #options.command > 0, "Provide a program command")
	local layout = {
		block = {
			flavor = "com.superlogical.terminal.shell",
			label = options.title,
			options = {
				shell = options.shell or "none",
				command = options.command,
				cwd = options.cwd,
				env = options.env,
				exit = { on_completion = not options.keep_open },
			},
		},
	}
	local placement = options.placement or "float"
	if placement == "float" then
		local window = options.window_id
		if not window then
			local found, _, err = M.find(ctx)
			if not found then return nil, err or "The original pane has closed" end
			window = found
		end
		return rex.session.new_layer({
			window_id = window,
			bounds = options.bounds or { 0.12, 0.1, 0.76, 0.8 },
			focus = options.focus ~= false,
			layout = layout,
		})
	end
	local directions = {
		left = { "horizontal", "before" },
		right = { "horizontal", "after" },
		above = { "vertical", "before" },
		below = { "vertical", "after" },
	}
	local direction = assert(directions[placement], "Unknown program placement")
	local ratio = options.ratio or 0.35
	assert(ratio > 0 and ratio < 1, "Program ratio must be between zero and one")
	return rex.session.new_split({
		anchor_id = ctx.block_id,
		direction = direction[1],
		side = direction[2],
		ratio = direction[2] == "before" and ratio or 1 - ratio,
		layout = layout,
		focus = options.focus ~= false,
	})
end

return M
