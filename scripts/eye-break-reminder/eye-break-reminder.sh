#!/usr/bin/env bash
#
# eye-break-reminder: 20-20-20 Rule Reminder for macOS
# Reminds you every 20 minutes to look away 20 feet for 20 seconds.
# Skips notification if laptop lid is closed or system is locked.

set -euo pipefail

LABEL="com.$(whoami).eyebreak"
PLIST_DIR="${HOME}/Library/LaunchAgents"
PLIST_PATH="${PLIST_DIR}/${LABEL}.plist"
TARGET_BIN_DIR="${HOME}/.local/bin"
TARGET_BIN="${TARGET_BIN_DIR}/eye-break-reminder"
SCRIPT_SOURCE="${BASH_SOURCE[0]}"

# Check if the laptop lid is closed (clamshell mode)
is_lid_closed() {
    if ioreg -r -k AppleClamshellState -d 1 2>/dev/null | grep -q '"AppleClamshellState" = Yes'; then
        return 0
    fi
    return 1
}

# Check if screen is locked
is_screen_locked() {
    if ioreg -n Root -d 1 2>/dev/null | grep -q -E '"IOConsoleLocked" = Yes|CGSSessionScreenIsLocked'; then
        return 0
    fi
    return 1
}

send_notification() {
    local title="$1"
    local subtitle="$2"
    local message="$3"
    local sound="${4:-Tink}"

    osascript <<EOF
display notification "${message}" with title "${title}" subtitle "${subtitle}" sound name "${sound}"
EOF
}

trigger_reminder() {
    local force="${1:-false}"

    if [ "$force" != "true" ]; then
        if is_lid_closed; then
            echo "[$(date '+%Y-%m-%d %H:%M:%S')] Lid is closed. Skipping reminder."
            return 0
        fi

        if is_screen_locked; then
            echo "[$(date '+%Y-%m-%d %H:%M:%S')] Screen is locked. Skipping reminder."
            return 0
        fi
    fi

    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Screen is active & lid is open. Firing 20-20-20 reminder..."
    send_notification "👁️ 20-20-20 Eye Break" "Look 20 feet (6m) away" "Look away from your screen for 20 seconds to relax your eyes." "Tink"

    # Count down 20 seconds
    sleep 20

    # Only fire completion chime if user hasn't locked/closed screen during the break
    if ! is_lid_closed && ! is_screen_locked; then
        send_notification "✅ Eye Break Complete" "20 seconds are up" "Great job! You can resume your work now." "Glass"
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] 20 seconds completed."
    fi
}

start_daemon() {
    mkdir -p "$PLIST_DIR"
    mkdir -p "${HOME}/Library/Logs"

    cat > "$PLIST_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>${LABEL}</string>
    <key>ProgramArguments</key>
    <array>
        <string>${TARGET_BIN}</string>
        <string>run</string>
    </array>
    <key>StartInterval</key>
    <integer>1200</integer>
    <key>RunAtLoad</key>
    <false/>
    <key>StandardOutPath</key>
    <string>${HOME}/Library/Logs/${LABEL}.out.log</string>
    <key>StandardErrorPath</key>
    <string>${HOME}/Library/Logs/${LABEL}.err.log</string>
</dict>
</plist>
EOF

    # Unload first if already loaded
    if launchctl list | grep -q "${LABEL}"; then
        launchctl unload "$PLIST_PATH" 2>/dev/null || true
    fi

    launchctl load "$PLIST_PATH"
    echo "✅ 20-minute eye break reminder service started (${LABEL})."
    echo "   Plist: ${PLIST_PATH}"
    echo "   Interval: 1200 seconds (20 minutes)"
}

stop_daemon() {
    if [ -f "$PLIST_PATH" ]; then
        if launchctl list | grep -q "${LABEL}"; then
            launchctl unload "$PLIST_PATH" 2>/dev/null || true
            echo "🛑 20-minute eye break reminder service stopped."
        else
            echo "ℹ️  Service is not currently running."
        fi
    else
        echo "ℹ️  No LaunchAgent plist found at $PLIST_PATH."
    fi
}

status_daemon() {
    echo "=== 20-20-20 Eye Break Reminder Status ==="
    echo -n "Lid status: "
    if is_lid_closed; then
        echo "🔒 Closed"
    else
        echo "📖 Open (or desktop display)"
    fi

    echo -n "Lock status: "
    if is_screen_locked; then
        echo "🔒 Locked"
    else
        echo "🔓 Unlocked"
    fi

    echo -n "LaunchAgent: "
    if launchctl list | grep -q "${LABEL}"; then
        echo "🟢 Active (scheduled every 20 minutes)"
    else
        echo "⚪ Inactive / Not loaded"
    fi
    echo "=========================================="
}

install_script() {
    mkdir -p "$TARGET_BIN_DIR"
    cp "$SCRIPT_SOURCE" "$TARGET_BIN"
    chmod +x "$TARGET_BIN"
    echo "📦 Installed executable to $TARGET_BIN"
    start_daemon
}

case "${1:-run}" in
    run)
        trigger_reminder false
        ;;
    test)
        echo "Running test reminder (bypassing lid/lock checks)..."
        trigger_reminder true
        ;;
    start|enable)
        start_daemon
        ;;
    stop|disable)
        stop_daemon
        ;;
    status)
        status_daemon
        ;;
    install)
        install_script
        ;;
    help|--help|-h)
        echo "Usage: $(basename "$0") [command]"
        echo ""
        echo "Commands:"
        echo "  run      Check lid/lock status and fire 20s reminder if active (default)"
        echo "  test     Fire a test reminder immediately regardless of lid/lock"
        echo "  start    Load the 20-minute LaunchAgent into launchd"
        echo "  stop     Unload and stop the 20-minute LaunchAgent"
        echo "  status   Show current lid status, lock status, and LaunchAgent status"
        echo "  install  Copy script to ~/.local/bin and enable LaunchAgent"
        ;;
    *)
        echo "Unknown command: $1"
        echo "Run '$0 help' for usage."
        exit 1
        ;;
esac
