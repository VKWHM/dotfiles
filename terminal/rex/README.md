# WHM personal Rex UI

The UI layer belongs to these dotfiles. Optimize daily workflows rather than
building a public framework. Keep Rex in charge of pane placement and the
existing Lua actions in charge of application behavior.

## Boundaries

- `whm/surface.lua`: open a command in a floating pane or split next to the
  invoking block, with explicit placement and optional working directory.
- `whm/ui.py`: terminal lifecycle, theme roles, safe text, cell clipping,
  layout helpers and editable text input.
- `whm/picker_ui.py`: fuzzy ranking, selection, shortcuts, preview and
  prompt UI. It returns original item indices, never executes actions.
- `whm/picker.lua` and `whm/picker.py`: existing Rex request and result bridge.
  The Lua action validates the selection and executes the callback against the
  original block. Native Rex dialogs remain the fallback.

## Add a picker

For a new Rex action, use the existing internal picker contract instead of
creating another executable or fzf invocation:

```lua
local picker = require("whm.picker")

rex.action({
	name = "whm_example",
	title = "Example…",
	run = function(ctx)
		picker.show(ctx, {
			title = "Example",
			placeholder = "Find an item",
			layout = "browser",
			items = {
				{ id = "one", title = "First", preview = "Details" },
				{ id = "two", title = "Second" },
			},
		}, function(id, origin)
			-- Perform the chosen operation in origin's context.
			print(id, origin.block_id)
		end)
	end,
})
```

Use `compact` for quick choices, `browser` for previews, and `inspector` for
large results. Prefer an existing Rex native input/picker for simple dialogs
when it is sufficient. Register any permanent shortcut in `whm/keymap.lua`.

For shell workflows, `whm-pick` provides the same renderer with stdin/stdout:

```sh
branch=$(git branch --format='%(refname:short)' | whm-pick --title "Switch branch") &&
  git switch -- "$branch"
```

Structured input can preserve an item's ID independently of its label:

```sh
printf '%s' '[{"id":"main","title":"Main branch","preview":"Stable checkout"}]' |
  whm-pick --json --preview --title "Branches"
```

## Add a custom pane program

Write a private Python program alongside the existing files. Use `ui.run`
to manage the controlling terminal and `Screen` methods to draw components.
A program returns when it is finished; it does not manage Rex pane IDs.

```python
from ui import PALETTES, run

def view(screen):
    while True:
        screen.window.erase()
        screen.text(0, 2, "My program", "accent")
        screen.text(2, 2, "Esc closes this pane", "muted")
        screen.window.refresh()
        if screen.read() in ("\x1b", "\x03"):
            return

run(view, PALETTES["mocha"])
```

Launch it from a named Lua action using the shared surface helper:

```lua
local surface = require("whm.surface")
local context = require("whm.context")
local profile = require("whm.profile")

rex.action({
	name = "whm_my_program",
	title = "My Program…",
	run = function(ctx)
		local dir = profile.picker_script:match("^(.*)/[^/]+$")
		return assert(surface.open(ctx, {
			title = "My Program",
			command = { profile.python, dir .. "/my_program.py" },
			cwd = context.pane_cwd(ctx),
			placement = "right",
			ratio = 0.35,
		}))
	end,
})
```

Placement can be `float` (with optional normalized `bounds`), `left`,
`right`, `above` or `below`. Split `ratio` is the share occupied by the new
program. This helper uses the invoking block rather than whichever pane happens
to be focused later. Programs must be installed on the executing Rex host;
remote native-picker fallback does not magically install custom programs.

## Roadmap

1. **Implemented:** private terminal primitives, personalized picker,
   existing picker migration, contextual surface helper, and shell composition.
2. Add providers for the highest-frequency remaining fzf workflows (file,
   directory, shell history) only when their individual needs are clear.
3. Add persistent sidebar or dashboard programs using real data from Rex events.
4. Extract a reusable list, tree or table only once two actual programs need it.

Keep the fzf shell completion/history integrations until their replacements
have been tested. The simple internal fuzzy matcher is not a complete fzf
query-language implementation. This renderer is terminal-cell based and maps
Catppuccin colors to the terminal's available palette; it is not an AppKit
embedding or a new native Rex block type.

## Verify

Run the standard-library tests from the repository root:

```sh
python3 -m unittest discover -s terminal/rex/tests -v
lua terminal/rex/tests/surface_test.lua
```

The Python tests include real pseudo-terminal input, resizing, shell output,
cancellation, multi-selection, prompt navigation and a mocked Rex CLI callback.
After installing on a Rex host, run `rex config check`, `rex config reload` and
exercise Open Project, Open Utility, Terminal History and their previews.
