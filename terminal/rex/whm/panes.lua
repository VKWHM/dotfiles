rex.bind("cmd+d", "pane.split", { direction = "right" })
rex.bind("shift+cmd+d", "pane.split", { direction = "down" })
rex.bind("cmd+r", "client.mode.enter", { name = "resize" })
rex.mode("resize", { exclusive = true })

for _, direction in ipairs({ "left", "down", "up", "right" }) do
	rex.bind("cmd+" .. direction, "pane.focus", { direction = direction })
	rex.bind("resize/" .. direction, "pane.resize", { direction = direction })
end

rex.bind("resize/enter", "client.mode.exit")
