local context = require("whm.context")
local M = {}

local function pick_task(tasks, title)
	local items = {}
	for _, task in ipairs(tasks) do
		items[#items + 1] = { id = task.id, title = task.title }
	end
	return rex.ui.pick({ title = title, items = items })
end

local function start_task(path, task, scry)
	local command = task.command
	if task.diagnostics and scry then
		command = { scry, "run", "--key", task.id, "--" }
		for _, arg in ipairs(task.command) do
			command[#command + 1] = arg
		end
	end
	local window, err = rex.session.new_window({
		window_label = task.title,
		layout = context.terminal(path, command, task.title, { on_completion = false }, "none"),
	})
	return assert(window, err)
end

function M.setup(profile)
	local last = {}

	rex.action({
		name = "whm_task_run",
		title = "Run Project Task…",
		category = "Project",
		keywords = "build test check lint",
		args = { task = "string?", path = "string?" },
		run = function(ctx, args)
			context.local_host(ctx)
			local path = args.path and context.absolute(args.path) or context.checkout(ctx)
			local common = context.common_checkout(path)
			local tasks = profile.tasks[path] or (common and profile.tasks[common])
			assert(tasks and #tasks > 0, "No project tasks configured for " .. path)
			local id = args.task or pick_task(tasks, "Run Project Task")
			if not id then return end
			for _, task in ipairs(tasks) do
				if task.id == id then
					local result = start_task(path, task, profile.scry_command)
					last[ctx.session_id] = { path = path, task = task }
					return result
				end
			end
			error("Unknown project task: " .. id, 0)
		end,
	})

	rex.action({
		name = "whm_task_rerun",
		title = "Rerun Last Project Task",
		category = "Project",
		keywords = "build test check retry",
		run = function(ctx)
			context.local_host(ctx)
			local run = assert(last[ctx.session_id], "Run a project task in this session first")
			return start_task(run.path, run.task, profile.scry_command)
		end,
	})

	rex.action({
		name = "whm_pi_open",
		title = "Open Pi in Checkout",
		category = "Project",
		keywords = "agent assistant",
		run = function(ctx)
			local path = context.checkout(ctx)
			local window, err = rex.session.new_window({
				window_label = "Pi",
				layout = context.terminal(path, { profile.pi_command or "pi" }, "Pi"),
			})
			return assert(window, err)
		end,
	})
end

return M
