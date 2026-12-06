local profile = require("whm.profile")
local keymap = require("whm.keymap")
require("whm.picker").setup(profile)
require("whm.workspace").setup(profile)
require("whm.resume").setup(profile)
require("whm.history").setup(profile)
require("plugins.rex-fingers.lua.rex-fingers").setup({
	binary = profile.hints_binary,
	key = keymap.fingers_key(profile),
	keyboard_layout = "qwerty-homerow",
	window_key = false,
	hint_position = "gutter",
	extra = {
		[[\b(?i:(?:[0-9a-f]{2}:){5}[0-9a-f]{2}|(?:[0-9a-f]{2}-){5}[0-9a-f]{2})\b]],
		[[\b(?i:[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})\b]],
		[[\b[0-9a-f]{12}(?:[0-9a-f]{52})?\b]],
		[[\bsha256:[0-9a-fA-F]{64}\b]],
	},
})
if profile.floats then
	require("whm.floats").setup()
end

keymap.setup(profile)
