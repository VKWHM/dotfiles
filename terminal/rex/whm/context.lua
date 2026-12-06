local M = {}

function M.local_host(ctx)
	assert(not ctx.server, "Run this action on the development server that owns the checkout")
end

function M.absolute(path)
	assert(path:sub(1, 1) == "/" and not path:find("%c"), "Enter an absolute directory path")
	local result, err = rex.exec({ "pwd", "-P" }, { cwd = path, timeout = 2 })
	assert(result and result.ok, err or "Cannot resolve directory: " .. path)
	return (result.stdout:gsub("\n$", ""))
end

function M.git_root(path)
	local result = rex.exec({ "git", "rev-parse", "--show-toplevel" }, { cwd = path, timeout = 2 })
	if result and result.ok then
		return (result.stdout:gsub("\n$", ""))
	end
end

function M.pane_cwd(ctx)
	assert(ctx.block_id, "Focus a terminal")
	local process, err = rex.block.call("com.superlogical.terminal", "process", { block_id = ctx.block_id })
	assert(process, err)
	local cwd = (process.foreground or {}).cwd or (process.child or {}).cwd
	assert(cwd and cwd ~= "", "The focused terminal did not report a directory")
	return cwd
end

function M.cwd(ctx)
	M.local_host(ctx)
	return M.pane_cwd(ctx)
end

function M.terminal(cwd, command, label, env)
	return {
		block = {
			flavor = "com.superlogical.terminal.shell",
			label = label,
			options = { cwd = cwd, command = command, env = env },
		},
	}
end

return M
