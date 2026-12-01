local context = require("whm.context")
local M = {}

local function set_state(layer_id, minimize)
	local result, err = rex.session.set_layer_state({
		layer_id = layer_id,
		state = minimize and "minimized" or "normal",
		focus = not minimize,
	})
	return assert(result, err)
end

local function toggle(ctx, title, command)
	context.local_host(ctx)
	local view, err = rex.session.view({})
	assert(view, err)

	local origin
	local prefix = title .. " · "
	for _, window in ipairs(view.windows or {}) do
		for _, layer in ipairs(window.layers or {}) do
			for _, block in ipairs(layer.blocks or {}) do
				if block.block_id == ctx.block_id then
					if layer.kind == "floating" and (block.label or ""):sub(1, #prefix) == prefix then
						return set_state(layer.layer_id, true)
					end
					origin = window
				end
			end
		end
	end
	assert(origin, "Focus a terminal in the checkout")

	local path = context.checkout(ctx)
	local hash, hash_err = rex.exec({ "git", "hash-object", "--stdin" }, { stdin = path, timeout = 2 })
	assert(hash and hash.ok, hash_err or "Cannot identify the checkout")
	local label = prefix .. hash.stdout:sub(1, 12)
	for _, layer in ipairs(origin.layers or {}) do
		local block = (layer.blocks or {})[1]
		if layer.kind == "floating" and block and block.label == label then
			return set_state(layer.layer_id, false)
		end
	end

	local result, create_err = rex.session.new_layer({
		window_id = origin.window_id,
		bounds = { 0.12, 0.1, 0.76, 0.8 },
		focus = true,
		layout = context.terminal(path, command, label),
	})
	return assert(result, create_err)
end

function M.setup()
	rex.action({
		name = "whm_git_show",
		title = "Show Git…",
		category = "Project",
		keywords = "lazygit review diff float",
		run = function(ctx) return toggle(ctx, "Git", { "lazygit" }) end,
	})
	rex.action({
		name = "whm_scratch_show",
		title = "Show Scratch Shell…",
		category = "Project",
		keywords = "shell scratch float",
		run = function(ctx) return toggle(ctx, "Scratch", nil) end,
	})
end

return M
