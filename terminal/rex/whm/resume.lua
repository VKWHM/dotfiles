local M = {}

function M.setup(profile)
	rex.set("resume.trust.pi", false)
	rex.set("resume.trust.opencode", false)
	if profile.nvim_session_dir then
		rex.set("resume.trust.whm_nvim", {
			command = { "nvim", "-S", rex.match.under(profile.nvim_session_dir) },
		})
	end
end

return M
