local profile = require("whm.profile")
require("whm.picker").setup(profile)
require("whm.workspace").setup(profile)
require("whm.resume").setup(profile)
require("whm.history").setup(profile)
require("plugins.rex-fingers.lua.rex-fingers").setup({
	binary = profile.hints_binary,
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
	if profile.mac_keys then
		rex.bind("alt+cmd+u", "whm_utility_open")
	end
end

if profile.mac_keys then
	rex.bind("alt+cmd+p", "whm_project_open")
	rex.bind("alt+cmd+a", "pane.view_activity")
end
