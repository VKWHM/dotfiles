rex.bind("cmd+t", "client.tab.new")
rex.bind("cmd+k", "session.switch")
rex.bind("shift+cmd+r", "client.config.reload")

for index = 1, 9 do
	rex.bind("cmd+" .. index, "client.tab.goto", { index = index })
end
