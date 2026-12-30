#!/bin/bash
# End-to-end test for macOS. Works in a temporary folder; your own install is not touched.
set -uo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
export CLAUDE_CONFIG_DIR="$work/claude dir"
mkdir -p "$CLAUDE_CONFIG_DIR"
set="$CLAUDE_CONFIG_DIR/settings.json"; app="$CLAUDE_CONFIG_DIR/claude-notify"
shots="${SHOTS_DIR:-$work}"
failed=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (expected '$3', got '$2')"; failed=$((failed + 1)); fi; }
json() { osascript -l JavaScript -e "ObjC.import('Foundation'); const s = JSON.parse(\$.NSString.stringWithContentsOfFileEncodingError('$set', 4, null).js); String($1)"; }
norm() { json 'JSON.stringify(s)'; }

# ---- installer
printf '%s' '{"model":"opus","note":"café <&>","hooks":{"Stop":[{"hooks":[{"type":"command","command":"echo hi"}]}]}}' > "$set"
before="$(norm)"
bash "$repo/install.sh" --no-app; check "install succeeds" $? 0
check "three events hooked, existing hook kept" "$(json '[s.hooks.Notification.length, s.hooks.PreToolUse.length, s.hooks.Stop.length, s.hooks.Stop[0].hooks[0].command]')" "1,1,2,echo hi"
sum="$(shasum "$set")"
bash "$repo/install.sh" --no-app > /dev/null; check "second install changes nothing" "$(shasum "$set")" "$sum"

# ---- events
echo '{"soundEnabled":false,"needsInput":{"popupSeconds":3},"finished":{"popupSeconds":3},"popup":{"size":7},"alertFrom":{"desktop":false}}' > "$app/config.json"
prompt='{"hook_event_name":"Notification","notification_type":"permission_prompt","session_id":"SID","cwd":"/work/demo","message":"TOPSECRET"}'

# name, entrypoint, input, popup expected (yes/no), screenshot name
run_case() {
  local out="$work/out" pid seen=no
  printf '%s' "$3" | CLAUDE_CODE_ENTRYPOINT="$2" TERM_PROGRAM= osascript -l JavaScript "$app/notify.js" > "$out" 2>&1 &
  pid=$!
  for _ in $(seq 1 150); do
    if ls "$app/state/" | grep -q '^slot-'; then
      seen=yes
      if [ -n "${5:-}" ]; then sleep 1; screencapture -x "$shots/$5.png" || true; fi
      break
    fi
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.1
  done
  wait "$pid"; check "$1: exit code" $? 0
  check "$1: popup" "$seen" "$4"
  check "$1: prints nothing" "$(cat "$out")" ""
}
run_case "question" cli '{"hook_event_name":"PreToolUse","tool_name":"AskUserQuestion","session_id":"dup","cwd":"/work/demo"}' yes question
run_case "same question again" cli "${prompt/SID/dup}" no
run_case "permission prompt" cli "${prompt/SID/one}" yes
run_case "finished" claude-vscode '{"hook_event_name":"Stop","session_id":"two","cwd":"/work/demo"}' yes finished
run_case "turned-off place" claude-desktop "${prompt/SID/three}" no
run_case "busy subagent" cli '{"hook_event_name":"Stop","session_id":"four","background_tasks":[{"type":"subagent","status":"running"}]}' no
check "log is empty" "$(cat "$app/notify.log" 2>/dev/null)" ""
run_case "bad input" cli 'TOPSECRET {' no
check "log leaves out the input" "$(grep -c TOPSECRET "$app/notify.log")" 0
check "no popup slots left behind" "$(ls "$app/state" | grep -c '^slot-')" 0

# ---- commands. Sound is only reported, because test machines may have no audio output.
check "status works" "$(osascript -l JavaScript "$app/notify.js" --status | head -1)" "Sound        off"
# Long enough that both popups are still up when the screenshot is taken
echo '{"soundEnabled":false,"needsInput":{"popupSeconds":9},"finished":{"popupSeconds":5}}' > "$app/config.json"
check "sound can be turned on" "$(osascript -l JavaScript "$app/notify.js" --sound on)" "sound is on"
osascript -l JavaScript "$app/notify.js" --test & sleep 5; screencapture -x "$shots/both.png" || true; wait
echo "log after --test:"; cat "$app/notify.log"
if [ "$shots" != "$work" ]; then cp "$app/notify.log" "$shots/"; fi   # uninstalling deletes it

# ---- uninstall
echo x > "$app/sounds/mine.wav"
bash "$repo/install.sh" --uninstall --no-app; check "uninstall succeeds" $? 0
check "settings are back to the original" "$(norm)" "$before"
check "only your own sounds are kept" "$(cd "$app" && find . -type f)" "./sounds/mine.wav"
echo '{ broken' > "$set"
bash "$repo/install.sh" --no-app > /dev/null 2>&1; check "broken settings are refused" "$?-$(cat "$set")" "1-{ broken"

rm -rf "$work"
echo "$failed failed"
[ "$failed" -eq 0 ]
