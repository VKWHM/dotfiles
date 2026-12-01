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

function M.common_checkout(path)
	local result = rex.exec({
		"git", "rev-parse", "--path-format=absolute", "--git-common-dir",
	}, { cwd = path, timeout = 2 })
	if result and result.ok then
		return result.stdout:match("^(.*)/%.git\n$")
	end
end

function M.checkout(ctx)
	M.local_host(ctx)
	assert(ctx.block_id, "Focus a terminal in the checkout")
	local process, err = rex.block.call("com.superlogical.terminal", "process", { block_id = ctx.block_id })
	assert(process, err)
	local cwd = (process.foreground or {}).cwd or (process.child or {}).cwd
	assert(cwd and cwd ~= "", "The focused terminal did not report a directory")
	return M.git_root(cwd) or M.absolute(cwd)
end

function M.terminal(cwd, command, label, exit, shell)
	return {
		block = {
			flavor = "com.superlogical.terminal.shell",
			label = label,
			options = { cwd = cwd, command = command, exit = exit, shell = shell },
		},
	}
end

return M
