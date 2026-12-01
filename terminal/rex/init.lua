local profile = require("whm.profile")
require("whm.workspace").setup(profile)
require("whm.tasks").setup(profile)
require("whm.resume").setup(profile)
if profile.scry_command then
	require("rex-scry")
end
if profile.floats then
	require("whm.floats").setup()
end

if profile.mac_keys then
	rex.bind("alt+cmd+p", "whm_project_open")
	rex.bind("alt+cmd+a", "pane.view_activity")
end
