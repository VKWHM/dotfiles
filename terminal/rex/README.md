# WHM personal Rex UI

This is a private Rust UI layer for WHM Shell, not a public framework.
Rex owns panes and focus; Lua owns application behavior and callbacks.
Rust owns terminal rendering, input, fuzzy matching and asynchronous previews.

## Boundaries

| Component | Responsibility |
| --- | --- |
| `whm/surface.lua` | Open a floating pane or contextual split |
| `whm/picker.lua` | Serialize requests and dispatch validated results |
| `whm-ui/src/ui.rs` | Ratatui terminal lifecycle, theme, text input and safe display |
| `whm-ui/src/model.rs` | Typed request and selection contracts |
| `whm-ui/src/picker.rs` | Nucleo ranking, keyboard navigation, layouts and selection |
| `whm-ui/src/preview.rs` | Tokio subprocess previews with cancellation and deadlines |
| `whm-ui/src/main.rs` | CLI and Rex request/result bridge |

Ratatui draws the interface; Crossterm reads terminal events; Tokio drives
input and preview jobs; Nucleo provides fuzzy ranking and matched positions.
Serde represents structured data. The package is private and installed by
the Rex Home Manager module. Native Rex dialogs remain the fallback.

For a manual installation, from the repository root:

```sh
cargo install --path terminal/rex/whm-ui --locked
```

Ensure `whm-pick` is on Rex's PATH, or set `WHM_PICKER_BINARY` to its
absolute path.

## Add a picker

Use the existing private picker contract rather than another fzf invocation:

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
			print(id, origin.block_id)
		end)
	end,
})
```

Use `compact` for quick choices, `browser` for previews, and `inspector` for
large results. Prefer Rex native dialogs when sufficient. Register permanent
shortcuts in `whm/keymap.lua`.

For the shell, the same renderer supports stdin/stdout composition:

```sh
branch=$(git branch --format='%(refname:short)' | whm-pick --title "Switch branch") &&
  git switch -- "$branch"

printf '%s' '[{"id":"main","title":"Main branch","preview":"Stable checkout"}]' |
  whm-pick --json --preview --title "Branches"
```

The UI renders to the controlling terminal, not stdout. Only selected IDs
are returned; cancellation exits 130.

## Add a custom pane program

Create `whm-ui/src/bin/my-program.rs`. Reuse the terminal lifecycle and
theme; use Ratatui widgets directly rather than creating a second widget library.
Tokio can coordinate input, subprocesses and domain-specific updates.

```rust
use crossterm::event::{Event, EventStream, KeyCode};
use futures_util::StreamExt;
use ratatui::widgets::Paragraph;
use whm_ui::{model::Request, ui::{Surface, Theme}};

#[tokio::main]
async fn main() -> anyhow::Result<()> {
    let theme = Theme::for_request(&Request::default());
    let mut surface = Surface::open()?;
    let mut events = EventStream::new();

    loop {
        surface.terminal().draw(|frame| {
            frame.render_widget(
                Paragraph::new("My program — Esc to close").style(theme.style()),
                frame.area(),
            );
        })?;
        match events.next().await.transpose()? {
            Some(Event::Key(key)) if key.code == KeyCode::Esc => break,
            None => break,
            _ => {}
        }
    }
    Ok(())
}
```

Cargo detects binaries in `src/bin`; rebuild the Home Manager package or run
`cargo install --path terminal/rex/whm-ui --locked`. Launch the binary from
a named Rex action:

```lua
local surface = require("whm.surface")
local context = require("whm.context")

rex.action({
	name = "whm_my_program",
	title = "My Program…",
	run = function(ctx)
		return assert(surface.open(ctx, {
			title = "My Program",
			command = { "my-program" },
			cwd = context.pane_cwd(ctx),
			placement = "right",
			ratio = 0.35,
		}))
	end,
})
```

Placement can be `float` (with optional normalized `bounds`), `left`,
`right`, `above` or `below`. Split `ratio` is the share occupied by the
new program. Programs run on the executing Rex host; remote native-picker
fallback does not install custom binaries.

## Roadmap

1. **Implemented:** private Rust UI foundation, personalized picker,
   existing picker migration, contextual surface helper, shell composition.
2. Add file, directory and shell history providers when their individual
   workflows justify replacing the remaining fzf integrations.
3. Add persistent sidebar and dashboard programs using actual Rex events.
4. Extract shared table/tree/list behavior only when two real programs need it.

Keep existing fzf integrations until their replacements have been tested.
Nucleo is not a complete fzf query-language implementation. The UI uses
terminal cells with Catppuccin RGB colors, not AppKit or native Rex block types.

## Verify

From the repository root:

```sh
cargo test --manifest-path terminal/rex/whm-ui/Cargo.toml --locked
cargo clippy --manifest-path terminal/rex/whm-ui/Cargo.toml --locked --all-targets -- -D warnings
lua terminal/rex/tests/surface_test.lua
```

On Linux, run `bash terminal/rex/whm-ui/tests/pty-smoke.sh` for pipeline,
keyboard, cancellation and mocked Rex callback coverage (requires util-linux
script, timeout and jq).

After installing on a Rex host, run `rex config check`, `rex config reload`
and exercise Open Project, Open Utility, Terminal History and their previews.
