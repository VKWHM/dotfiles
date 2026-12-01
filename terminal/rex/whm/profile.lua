local profile = {
	mac_keys = true,
	roots = { os.getenv("HOME") },
	tasks = {},
	hosts = {},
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
