# 20-20-20 Eye Break Reminder

A lightweight reminder utility for macOS that implements the **20-20-20 rule**:
> Every 20 minutes, look at an object at least 20 feet (6 meters) away for 20 seconds.

## Features

- **Lid Awareness**: Checks `AppleClamshellState`. If laptop lid is closed (e.g. clamshell mode or sleeping), skips the notification.
- **Lock Screen Awareness**: Checks `IOConsoleLocked` and `CGSSessionScreenIsLocked`. If screen is locked or display asleep, skips the notification.
- **Audible 20-second Break**: Chimes gently when the break starts, counts down 20 seconds, and sounds a completion chime when finished.
- **Native macOS Integration**: Runs as a low-overhead `launchd` LaunchAgent every 20 minutes (1200 seconds) without draining battery.

## Usage

### CLI Commands

```bash
# Check current status (lid, lock, LaunchAgent)
eye-break-reminder status

# Run a single check (fires reminder only if lid is open and screen is unlocked)
eye-break-reminder run

# Fire an immediate test reminder (bypassing lid/lock checks)
eye-break-reminder test

# Enable / start the 20-minute background reminder
eye-break-reminder start

# Disable / stop the background reminder
eye-break-reminder stop
```

## Adding to Apple Shortcuts App (Shortcuts.app)

If you would like to have this in the macOS **Shortcuts** app (to trigger via Menu Bar, Siri, or a keyboard shortcut):

1. Open **Shortcuts.app** on macOS.
2. Click **+** (New Shortcut).
3. Name it: `20-20-20 Eye Break`.
4. In the action search bar on the right, search for **Run Shell Script**.
5. Drag "Run Shell Script" into the shortcut and set the script to:
   ```bash
   /Users/vkwhm/.local/bin/eye-break-reminder run
   ```
6. (Optional) In the Shortcut Details panel (icon on right):
   - Check **Use as Quick Action** / **Pin in Menu Bar**
   - Click **Add Keyboard Shortcut** (e.g. `⌥⇧B` or whatever you prefer).
