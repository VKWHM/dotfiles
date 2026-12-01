local M = {}

function M.setup(profile)
	if profile.pi_resume then
		rex.set("resume.trust.whm_pi", { command = { "pi", "--session", rex.match.uuid } })
	end
	if profile.nvim_session_dir then
		rex.set("resume.trust.whm_nvim", {
			command = { "nvim", "-S", rex.match.under(profile.nvim_session_dir) },
		})
	end
end

return M
