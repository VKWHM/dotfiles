local config_home = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
local profile = {
	mac_keys = true,
	floats = true,
	roots = { os.getenv("HOME") },
	hosts = {},
	hints_binary = config_home .. "/rex/plugins/rex-fingers/bin/rex-fingers",
	command_output = config_home .. "/rex/whm/command_output.py",
	python = "python3",
	picker_binary = os.getenv("WHM_PICKER_BINARY") or "whm-pick",
}

local loaded, settings = pcall(require, "whm_profile")
if loaded then
	for key, value in pairs(settings) do
		profile[key] = value
	end
elseif not tostring(settings):match("module '?whm_profile'? not found:") then
	error(settings, 0)
end

return profile
