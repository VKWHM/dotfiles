package.path = "terminal/rex/?.lua;" .. package.path

local call
rex = {
	session = {
		view = function()
			return {
				windows = {
					{ window_id = "first", layers = {
						{ layer_id = "tiled", kind = "tiled", blocks = { { block_id = "origin" } } },
					} },
					{ window_id = "second", layers = {} },
				},
			}
		end,
		new_layer = function(args)
			call = args
			return { layer_id = "new" }
		end,
		new_split = function(args)
			call = args
			return { block_id = "new" }
		end,
	},
}
local surface = require("whm.surface")
local ctx = { block_id = "origin" }
local window, layers, err, whole = surface.find(ctx)
assert(window == "first" and layers.tiled and not err and whole)
assert(surface.open(ctx, { title = "Test", command = { "program", "arg" } }))
assert(call.window_id == "first" and call.focus and call.layout.block.options.exit.on_completion)
assert(call.layout.block.options.command[2] == "arg")
assert(surface.open(ctx, { command = { "program" }, placement = "right", ratio = 0.25, focus = false }))
assert(call.anchor_id == "origin" and call.direction == "horizontal" and call.side == "after")
assert(call.ratio == 0.75 and not call.focus)
assert(surface.open(ctx, { command = { "program" }, placement = "above", ratio = 0.25, keep_open = true }))
assert(call.direction == "vertical" and call.side == "before" and call.ratio == 0.25)
assert(not call.layout.block.options.exit.on_completion)
local missing, why = surface.open({ block_id = "missing" }, { command = { "program" } })
assert(not missing and why)
assert(not pcall(surface.open, ctx, { command = { "program" }, placement = "bad" }))
print("surface tests passed")
