require("plugins.rex-navigator.rex.navigator").setup()
require("plugins.rex-worktrunk").setup({ picker = "native" })
require("plugins.rex-fzf-links").setup({})

rex.bind("shift+cmd+g", "worktree")
rex.bind("shift+cmd+l", "pick_link")
