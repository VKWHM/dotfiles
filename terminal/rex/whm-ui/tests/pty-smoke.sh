#!/usr/bin/env bash
# Linux util-linux script provides a controlling terminal for the Rust binary.
set -euo pipefail
cd "$(dirname "$0")/.."
cargo build --locked
BIN="$PWD/target/debug/whm-pick"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export BIN work WHM_APPEARANCE=dark

run_case() {
    local keys="$1" expected="$2" status="$3" command="$4" rc=0
    (sleep .25; printf '%b' "$keys"; sleep .25) |
        timeout 5 script -qec "stty rows 24 cols 100; $command" /dev/null > "$work/render" || rc=$?
    test "$rc" = "$status"
    diff -u <(printf '%b' "$expected") "$work/result"
}

run_case 'bet\r' 'beta\n' 0 'printf "alpha\nbeta\n" | "$BIN" > "$work/result"'
run_case '\x0a\r' 'beta\n' 0 'printf "alpha\nbeta\n" | "$BIN" > "$work/result"'
run_case '\t\t\r' 'alpha\nbeta\n' 0 'printf "alpha\nbeta\ngamma\n" | "$BIN" --multi > "$work/result"'
run_case '\x1b' '' 130 'printf "alpha\nbeta\n" | "$BIN" > "$work/result"'
run_case '\x03' '' 130 'printf "alpha\nbeta\n" | "$BIN" > "$work/result"'
run_case 'Main\r' 'stable\n' 0 'printf "%s" "[{\"id\":\"stable\",\"title\":\"Main branch\",\"preview\":\"sample\"}]" | "$BIN" --json --preview > "$work/result"'

mkdir "$work/bin"
cat > "$work/bin/rex" <<'MOCK'
#!/bin/sh
printf '%s\n' "$@" > "$work/args"
cat > "$work/callback"
MOCK
chmod +x "$work/bin/rex"
export REX_BIN_DIR="$work/bin"

staged=$(printf '%s' '{"title":"Test","session":"s", "block":"b", "client":"c", "server":"socket", "items":["alpha","beta"],"secondary":"Alternate"}' | "$BIN" stage)
export stage_path=$(jq -r .path <<< "$staged")
token=$(jq -r .token <<< "$staged")
run_case '\x0a\x1b\r' '' 0 '"$BIN" show "$stage_path" > "$work/result"'
test ! -e "$stage_path"
jq -e --arg token "$token" '.token == $token and .indices == "2" and .key == "alt-enter"' "$work/callback"
grep -qx whm_picker_complete "$work/args"
printf 'PTY smoke tests passed\n'
