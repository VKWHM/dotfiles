# WHM Shell - Advanced Nix-Powered Development Environment

<!--toc:start-->
- [WHM Shell - Advanced Nix-Powered Development Environment](#whm-shell-advanced-nix-powered-development-environment)
  - [🌟 Key Features](#🌟-key-features)
  - [📁 Project Structure](#📁-project-structure)
  - [🚀 Quick Start](#🚀-quick-start)
  - [⚙️ Configuration](#️-configuration)
  - [🛠 Development & Customization](#-development--customization)
  - [🤝 Contributing](#🤝-contributing)
  - [📄 License](#📄-license)
  - [🙏 Acknowledgements](#🙏-acknowledgements)
<!--toc:end-->

A comprehensive, Nix-powered development environment that streamlines system configuration and enhances productivity across macOS (Darwin) and Linux (NixOS). This repository leverages **Nix Flakes** and **Home Manager** for declarative, reproducible system management with a carefully crafted ecosystem of tools, editors, and shell configurations.

## 🌟 Key Features

### **Declarative System Management**

- **NixOS & nix-darwin**: Full system configuration for Linux and macOS
- **Home Manager**: Declarative user environment and dotfiles management
- **Nix Flakes**: Reproducible, version-locked configurations
- **Multi-architecture**: Support for x86_64 and aarch64 platforms

### **Advanced Editor (Neovim)**

- **LazyVim-based**: Modern Lua configuration with lazy-loading plugins
- **AI Integration**: Copilot for intelligent code completion and commit message generation
- **LSP Support**: Nixd, yamlls, and comprehensive language server ecosystem
- **Custom Plugins**: cowboy.nvim (development utilities), smear-cursor (smooth visual cursor)
- **Completion**: Blink.cmp for advanced fuzzy completion
- **Enhanced Debugging**: Integrated debugging tools and enhanced markdown support

### **Terminal & Shell Excellence**

- **WezTerm**: Modern terminal emulator with dynamic theming and persistent sessions
- **Rex** — Git checkout sessions and native Activity on macOS.
- **Tmux on Linux**:
  - FZF-powered search (URLs, Base64, file paths, Docker IDs, IPs, etc.)
  - Enhanced buffer management with PCRE regex support
  - floax plugin for floating windows
- **Starship Prompt**: Beautiful, modular shell prompt with Catppuccin theme variants
- **Zsh**: Oh-My-Zsh integration with custom aliases, functions, and enhanced workflows
- **Advanced FZF**: Customizable preview commands and search integration

### **Dynamic Theme Management**

- **AppearanceWatcher**: Swift-based utility for macOS system appearance changes
- **GnomeWatcher**: C-based utility for GNOME theme monitoring
- **Catppuccin Integration**: Latte (light) and Mocha (dark) theme variants
- **Real-time Syncing**: Automatic theme updates across Neovim, Zsh, and all terminal applications
- **Signal-based**: Uses SIGUSR1/SIGUSR2 for fast, responsive theme switching

### **Development Tools & CLI Integration**

- **FZF**: Advanced fuzzy finder with preview capabilities
- **Bat**: Syntax highlighting with theme synchronization
- **Btop**: System resource monitoring with dynamic theming
- **Sesh**: Session manager for shell environments
- **Gemini CLI**: Integration for AI-powered development assistance
- **Git**: Enhanced workflow with custom aliases and utilities

## 📁 Project Structure

```plaintext
whm_shell/
├── nixos-config/                 # Core Nix configuration system
│   ├── flake.nix                # Flake entry point with inputs and outputs
│   ├── flake.lock               # Dependency lock file
│   ├── hosts/                   # Host-specific configurations
│   │   ├── darwin/              # macOS (nix-darwin) configuration
│   │   └── nixos/               # NixOS system configuration
│   ├── modules/                 # Reusable Nix modules
│   │   ├── darwin/              # macOS-specific modules (apps, brews, casks, home-manager)
│   │   ├── nixos/               # NixOS-specific modules (polybar, rofi, disk-config, packages)
│   │   └── shared/              # Cross-platform modules
│   │       ├── programs/        # Program configs (bat, btop, fzf, sesh, starship, tmux, zsh)
│   │       └── utils/           # Utility modules (Catppuccin theming, theme management)
│   ├── apps/                    # Flake apps (apply, build-switch scripts)
│   └── overlays/                # Custom Nix package overlays
├── editor/                      # Editor configurations
│   ├── nvim/                   # Neovim configuration (LazyVim-based)
│   │   ├── init.lua            # Neovim entry point
│   │   ├── lua/
│   │   │   ├── config/         # Core configuration (keymaps, options, utils)
│   │   │   └── plugins/        # Plugin specifications (copilot, completion, lsp, ui, etc.)
│   │   ├── lsp/                # Language server configurations
│   │   └── lazyvim.json        # LazyVim preferences
│   ├── nvim-plugins/           # Custom Neovim plugins
│   │   └── cowboy.nvim/        # Development workflow enhancements
│   └── vimrc                   # Vim configuration (fallback/alternative)
├── scripts/                     # Custom utility tools
│   ├── AppearanceWatcher/       # Swift tool for macOS appearance detection
│   └── GnomeWatcher/            # C tool for GNOME theme monitoring
├── shell/                       # Shell configuration files
│   ├── aliases.sh              # Zsh aliases (keyboard layouts, config editing, ls/cd enhancements, etc.)
│   ├── config.sh               # Core Zsh configuration
│   ├── functions.sh            # Custom shell functions
│   ├── p10k.zsh                # Powerlevel10k prompt configuration
│   ├── starship_latte.toml     # Starship config (light theme)
│   └── starship_mocha.toml     # Starship config (dark theme)
├── terminal/                    # Terminal emulator configurations
│   ├── rex/                    # Modular Rex configuration for macOS
│   ├── tmux.conf               # Tmux configuration (vi mode, mouse, key bindings)
│   └── wezterm/                # WezTerm configuration (events, keymaps, plugins, themes)
├── flake.nix                    # Main Nix flake configuration
├── install.sh                   # Bootstrap installer script (non-Nix systems)
└── AGENTS.md                    # Project guide and coding standards
```

## 🚀 Quick Start

### Prerequisites

- **Nix**: Install with flakes support (`nix --version` and `nix flake --help`)
- **Git**: For repository management and version control

### Installation

#### Option 1: Clone to ~/.whm_shell (Recommended)

```bash
git clone https://github.com/vkwhm/whm_shell.git ~/.whm_shell
cd ~/.whm_shell
```

#### Option 2: Clone to Custom Location

```bash
git clone https://github.com/vkwhm/whm_shell.git /path/to/location
cd /path/to/location
# Update paths in your host configuration accordingly
```

### Applying Configuration

**For macOS (Darwin):**

```bash
nix run .#build-switch
```

**For NixOS:**

```bash
home-manager switch --flake .#x86_64-linux     # x86_64 headless
home-manager switch --flake .#aarch64-linux    # ARM64 headless
home-manager switch --flake .#x86_64-linux-desktop    # x86_64 with GUI
home-manager switch --flake .#aarch64-linux-desktop   # ARM64 with GUI
```

### Embed WHM in a headless NixOS host

Import Home Manager and `whm.nixosModules.whm-shell` in your NixOS
configuration, then point WHM at an existing user:

```nix
programs.whm-shell = {
  enable = true;
  user = "vkwhm";
};
```

Home Manager links the pinned source at `~/.whm_shell` and imports WHM's
shared terminal and development modules. SSH clients may send
`WHM_APPEARANCE=Light` or `WHM_APPEARANCE=Dark`. Neovim installs its plugins
on first use and keeps its mutable LazyVim settings in the user's home.

**For Generic Linux (without Home Manager):**

```bash
./install.sh -a  # Install all tools and link configs
```

### Verification

```bash
# Verify Nix configuration
nix flake check

# Test Neovim configuration
nvim --version && nvim +checkhealth

# Test shell configuration
zsh -i -c 'echo "Shell initialized successfully"'
```

## ⚙️ Configuration

### Core Configuration Options

The main configuration is managed through `nixos-config/modules/shared/whmconfig.nix` with the following options:

```nix
home.whmConfig = {
  enable = true;                  # Enable WHM configuration
  dotDir = ".whm_shell";          # Directory name (relative to home)
  repo = "vkwhm/whm_shell";       # GitHub repository
  link = {
    nvim = true;                  # Link Neovim config
    vim = true;                   # Link Vim config
    tmux = true;                  # Link Tmux config
    wezterm = true;               # Link WezTerm config
  };
};
```

### Platform-Specific Customization

**macOS (Darwin):**
- Edit `nixos-config/hosts/darwin/default.nix` for system settings
- Customize applications in `nixos-config/modules/darwin/apps.nix`
- Add Homebrew packages in `nixos-config/modules/darwin/brews.nix`

**NixOS:**
- Edit `nixos-config/hosts/nixos/default.nix` for NixOS settings
- Configure system services in `nixos-config/modules/nixos/`
- Customize desktop environment in `nixos-config/modules/nixos/config/`

**All Platforms:**
- Configure programs in `nixos-config/modules/shared/programs/` (bat, fzf, tmux, starship, zsh, etc.)
- Customize theme settings in `nixos-config/modules/shared/utils/theme.nix`

### Enabling/Disabling Features

Most tools can be toggled by setting them to `false` in your host configuration:

```nix
programs.fzf.enable = false;        # Disable FZF
programs.bat.enable = false;        # Disable Bat
programs.starship.enable = false;   # Disable Starship
programs.tmux.enable = false;       # Disable Tmux
```

### Neovim Plugin Configuration

Edit `editor/nvim/lua/plugins/` to enable/disable plugins:

```lua
-- In editor/nvim/lua/plugins/main.lua
{
  "plugin/name",
  enabled = true,  -- Set to false to disable
  opts = { ... },
}
```

## 🛠 Development & Customization

### Building & Testing

```bash
# Check Nix flake for errors
nix flake check

# Build derivation without applying
nix build .#homeManagerConfigurations.x86_64-linux.activationPackage

# Test Neovim plugins
busted editor/nvim-plugins/cowboy.nvim/tests/

# Build theme watchers
cd scripts/GnomeWatcher && make build
cd scripts/AppearanceWatcher && make build
```

### Common Workflows

**Rebuild after configuration changes:**
```bash
# macOS
nix run .#build-switch

# Linux
home-manager switch --flake .#x86_64-linux
```

**Update dependencies:**
```bash
nix flake update
```

**Rollback to previous configuration:**
```bash
# On macOS, configurations are kept in /nix/var/nix/profiles/per-user/$USER/home-manager*
home-manager generations
home-manager --switch-generation N
```

### Theme Customization

**Switch themes dynamically:**
- macOS: System Appearance settings (AppearanceWatcher handles sync)
- Linux GNOME: Settings > Appearance (GnomeWatcher handles sync)

**Modify theme colors:**
1. Edit `nixos-config/modules/shared/utils/catppuccin.nix` for Catppuccin integration
2. Adjust colors in shell configs: `shell/starship_*.toml`
3. Customize Neovim theme in `editor/nvim/lua/config/options.lua`

## 🤝 Contributing

1. **Fork** the repository
2. **Create** a feature branch: `git checkout -b feature/your-amazing-feature`
3. **Test** your changes:
   ```bash
   nix flake check
   # Test on your platform before committing
   ```
4. **Commit** using conventional commits:
   ```bash
   git commit -m "feat(module): add your amazing feature"
   # Include a descriptive commit body
   ```
5. **Push** to your fork and create a pull request

### Coding Standards

- **Nix**: 2-space indentation, lowercase attribute names with hyphens
- **Lua**: Tab indentation (4-space equivalent), snake_case naming
- **Shell**: Double quotes for variables, single quotes for literals
- See `AGENTS.md` for detailed conventions

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 🙏 Acknowledgements

- **NixOS Community**: Powerful declarative package management and system configuration
- **LazyVim**: Excellent Neovim configuration framework and plugin ecosystem
- **Catppuccin**: Beautiful, accessible color scheme with thoughtful theming
- **Home Manager**: Making dotfiles and user environment management declarative
- **Open Source Community**: Countless tools and frameworks that make this possible

---

**Note**: This project has evolved from a simple dotfiles collection into a comprehensive, Nix-powered development environment with reproducible configurations, modular architecture, and cross-platform consistency. The architecture prioritizes maintainability, extensibility, and seamless user experience across macOS and Linux platforms.

### Rex development workspaces

Rex.app is a prerequisite on macOS. The Darwin Home Manager profile supplies
the configuration and pinned Worktrunk and rex-fingers integrations. Apply it with
`nix run .#build-switch`. Run `rex config check` and `rex config reload` in a
Rex pane after applying configuration changes.

Use **Rex Keybindings…** in the command palette or press **⌘;**, then **?**, to
search the configured shortcuts. Enable **Show key sequence hints** under
**Settings → Terminal → Keyboard** to see each leader sequence's next keys.
App-level shortcuts take precedence over the repository keymap.

Use **⌃⌘H/J/K/L** to focus panes, **⇧⌘H/L** to cycle tabs, and **⇧⌘K/J** to
cycle sessions. Press **⌘;**, then **l**, for layout mode. In that mode,
**H/J/K/L** focus, **Shift** moves, **Control** resizes, and **Option** splits
in the same directions. Press **Enter** or **Escape** to exit.

Press **⇧⌘F** for home-row smart hints. Type a hint to copy its value, hold
Shift to paste it into the pane, or hold Control to open a URL or local path.
Escape closes the hints. Hints include
paths, URLs, email and IP addresses, UUIDs, short Docker IDs, Docker digests,
and MAC addresses.
Hints use the live screen. Output that scrolls off while hints are active can
retain its hint letters in scrollback.

Each new checkout session opens Neovim beside a shell. Use **Worktree: switch /
create…** from a checkout and **Worktree: remove…** when you are ready to remove
it. Worktrunk displays its hooks and prompts in a float during creation and
removal. Open an existing session from Go to Anything. The `tp` shell helper
continues to serve tmux sessions.

**Open Project…**, **Open Utility…**, and the **Terminal History** actions
share WHM's own Catppuccin-styled terminal UI that follows the configured
appearance. Rex hosts the panes; WHM controls their contents without requiring
fzf for these pickers.
Utilities use a compact layout with the working directory in the footer.
Projects and pane selection use a larger browser. Command history and output
use the widest layout. Previews sit beside the list on wide windows and below
it on narrow windows. Project previews show Git status and recent commits.

Type to filter, move with Ctrl+J/K, Ctrl+N/P or the arrow keys, and press
Enter to select. In multi-select pickers, Tab and Shift+Tab mark and move,
and Ctrl+A toggles all selections. Ctrl+R or Ctrl+/ toggles available
previews, Ctrl+T toggles wrapping, and Ctrl+E/Y, Ctrl+D/U and Ctrl+F/B scroll
by line, half-page and page, respectively. Esc backs up a step where the
footer says **Back**. Ctrl+C closes the picker.
Project session switching from the float uses Rex's
**Settings → Rex Server → Remote Control** setting. Set
`home.whmConfig.rex.nativePickers = true` to use the command palette layout
for these pickers. The command palette also serves as the fallback when the
local UI cannot be staged or the target is a remote Rex server. Native dialogs
use Rex's own navigation keys. Individual Command History actions are also
available in the command palette.

#### Personal pane programs

WHM's internal UI is intentionally small: no plugin SDK, standalone framework,
or new toolchain. The existing Rex Lua actions keep ownership of their data and
callbacks. Rust, Ratatui, Tokio and Nucleo power the advanced pickers in
ordinary Rex panes, not native macOS widgets. Existing fzf integrations outside
these pickers are unchanged.

After applying the Rex Home Manager module, use the same picker from a shell:

```sh
fd --type f | whm-pick --title "Files"
git branch --format='%(refname:short)' | whm-pick --title "Branches"
printf '%s\n' "one" "two" | whm-pick --multi
```

It reads newline-delimited items from stdin and prints only the selected
original values to stdout. Escape or Ctrl+C cancels without returning a value
(exit 130). `--json` accepts a JSON array of strings or objects with an `id`
and optional `title`, `subtitle`, `detail`, `icon`, `disabled`, and `preview`.
`--preview` displays the preview panel. The UI uses the controlling terminal,
so command substitution and pipelines remain composable. With the manual
installer, first run `cargo install --path terminal/rex/whm-ui --locked`
and ensure Cargo's bin directory is on PATH for Rex (or set `WHM_PICKER_BINARY`).

See [the personal UI guide](terminal/rex/README.md) for adding a picker, a
custom pane program, and the implementation roadmap.

In **Settings → Notifications → Program Activity**, keep tab indicators on
and limit notifications and sounds to **Blocked** and **Error** if you want
Rex to interrupt you only when action is needed.

The Darwin profile enables these features. Other hosts can opt in through
`home.whmConfig.rex`.

- `floats` adds **Open Utility…** to the command palette. It opens Scratch
  Shell, Lazygit, Yazi, Btop, Lazydocker, Manual Pages, Calculator (`bc`), and
  Database Client (`sqlite3`) in floating panes. The picker marks executables
  missing from the Rex server's login shell PATH.
- `nvimResume` enables per-instance editor session restore with Neovim 0.12+.

Utilities open in the focused terminal's working directory. Selecting the
same utility again from the same tab and directory raises its existing float.
Selecting it from inside its own float minimizes it. Manual Pages asks for a
page each time. SQLite starts in memory and accepts `.open filename.db` to
work with a local database. **Show Git…** and **Show Scratch Shell…** still
open at the checkout root when you're in a Git checkout.

#### Command history and output

Open a new Zsh pane after applying and reloading the configuration. The
**Terminal History** actions appear in Rex's command palette.

| Action | Behavior |
| --- | --- |
| **Command History…** | Enter copies the command, Alt+Enter inserts it for editing, and Ctrl+O opens the action menu. In the menu, press y to copy the command, o to copy output, e to edit, x to export, or s to send to a pane. Esc returns to the selected command. |
| **Copy Command…** | Copy a completed command from the focused pane. |
| **Edit Command…** | Insert the command at the current Zsh cursor for editing. Press Enter yourself to run it. |
| **Copy Output…** | Copy the displayed output of one command. |
| **Export Output…** | Save one command's output as text or HTML to a file on the Rex server. The destination must be a new file. |
| **Send to Another Pane…** | Insert the chosen command or its output at an idle Zsh prompt in another pane of the session. |
| **Search Output Across Panes…** | Select terminals, search, then choose a match to copy its line. Going back from results keeps the search text and selected panes. |

The shell records command text and output boundaries in pane scrollback.
Recall covers commands run after the integration loads. Leading-space
commands are skipped when Zsh has `HIST_IGNORE_SPACE` enabled. Command pickers
and cross-pane search read up to the last 1 MiB of each capture. Command text
and editor insertion support up to 16 KiB. Copy uses the clipboard on the Rex
server's desktop.

Use Rex's native **⌘↑** and **⌘↓** to jump between prompts, **⇧⌘C** for copy
mode, and `rex capture --format=html` to export an entire terminal.

On a Linux development host with Rex Server installed, enable the same
Home Manager module with `home.whmConfig.rex.enable = true` and declare its own
absolute project roots. Connect from Rex with its `ssh://` endpoint. File
operations belong to the server that owns the checkout.
Use the client's **Forward Port…** action for remote development servers.

For a manual macOS setup, `./install.sh -c` links the baseline configuration
and fetches the pinned Rex plugins. The manual installer builds rex-fingers
with Go 1.26 or newer on PATH. The Home Manager profile supplies the
optional packages and per-host settings.
