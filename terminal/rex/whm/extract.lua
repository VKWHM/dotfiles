local api = require("fzf_links.rexapi")
local scrollback = require("fzf_links.scrollback")

local hex = "%x"
local uuid = table.concat({ hex:rep(8), hex:rep(4), hex:rep(4), hex:rep(4), hex:rep(12) }, "%-")
local patterns = {
	{ "Email", "[%w._%%+%-]+@[%w.%-]+%.%a%a+" },
	{ "UUID", "%f[%x]" .. uuid .. "%f[^%x]" },
	{ "Docker ID", "%f[%x]" .. hex:rep(12) .. "%f[^%x]" },
	{ "MAC", ("%x%x:"):rep(5) .. "%x%x" },
	{ "MAC", ("%x%x%-"):rep(5) .. "%x%x" },
	{ "IPv4", "%f[%d]%d%d?%d?%.%d%d?%d?%.%d%d?%d?%.%d%d?%d?%f[^%d]" },
	{ "Number", "%f[%w]%d%d%d%d+%f[^%w]" },
}

local function valid_ip(value)
	for octet in value:gmatch("%d+") do
		if tonumber(octet) > 255 then
			return false
		end
	end
	return true
end

local function copy_value(ctx)
	local text, err = scrollback.tail(function(method, args)
		return api.terminal_call(ctx, method, args)
	end, 128 * 1024)
	assert(text, err)
	local items, seen = {}, {}
	local function add(kind, value)
		if value and not seen[value] and #items < 500 then
			seen[value] = true
			table.insert(items, { id = value, title = value, subtitle = kind })
		end
	end
	local lines = {}
	for line in text:gmatch("[^\r\n]+") do
		table.insert(lines, line)
	end
	for i = #lines, 1, -1 do
		local line = lines[i]
		add("Command", line:match("%s+(.+)$") or line:match("%s+(.+)$"))
		for _, pattern in ipairs(patterns) do
			for value in line:gmatch(pattern[2]) do
				if pattern[1] ~= "IPv4" or valid_ip(value) then
					add(pattern[1], value)
				end
			end
		end
		if #items == 500 then break end
	end
	if #items == 0 then return end
	local value, why = rex.ui.pick({ title = "Copy from pane", items = items })
	if value then
		assert(api.run({ "/usr/bin/pbcopy" }, { stdin = value, timeout = 5 }))
	elseif why ~= "cancelled" and why ~= "timeout" then
		error(tostring(why))
	end
end

rex.action({ name = "whm_copy_value", title = "Copy a value from pane output", run = copy_value })
rex.bind("shift+cmd+y", "whm_copy_value")
