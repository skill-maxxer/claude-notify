#!/bin/bash
# Installs Claude Alerts on a Mac, or removes it with --uninstall.
# Safe to run again: it updates the scripts and never adds a second copy of the hooks.
set -euo pipefail

uninstall=no
make_app=yes
for arg in "$@"; do
  case "$arg" in
    --uninstall) uninstall=yes ;;
    --no-app) make_app=no ;;
    *) echo "Use: bash install.sh [--uninstall] [--no-app]"; exit 2 ;;
  esac
done

if [ "$(uname -s)" != "Darwin" ]; then
  echo "This installer is for macOS. On Windows, run install.ps1."
  exit 1
fi

here="$(cd "$(dirname "$0")" && pwd)"
claude_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
mkdir -p "$claude_dir"
claude_dir="$(cd "$claude_dir" && pwd)"
target="$claude_dir/claude-notify"
settings="$claude_dir/settings.json"
app="$HOME/Applications/Claude Alerts.app"

if [ "$uninstall" = yes ]; then
  osascript -l JavaScript "$here/mac/hooks.js" remove "$settings"
  if [ "$make_app" = yes ] && [ -d "$app" ]; then rm -rf "$app"; fi
  if [ -d "$target" ]; then
    rm -f "$target/notify.js" "$target/config.json" "$target/config.json.bad" "$target/notify.log" "$target/.DS_Store"
    rm -rf "$target/state"
    # rmdir only removes empty folders, so your own sounds are kept
    rmdir "$target/sounds" 2>/dev/null || true
    rmdir "$target" 2>/dev/null || echo "Kept your own files in $target"
  fi
  echo "Claude Alerts is uninstalled."
  exit 0
fi

mkdir -p "$target/sounds" "$target/state"
cp "$here/mac/notify.js" "$target/notify.js"
osascript -l JavaScript "$here/mac/hooks.js" add "$settings" "$target/notify.js"

if [ "$make_app" = yes ]; then
  mkdir -p "$HOME/Applications"
  if [ -d "$app" ]; then rm -rf "$app"; fi
  # A tiny app that opens the settings. Building it here means macOS does not treat it as a download.
  osacompile -o "$app" \
    -e "do shell script \"/usr/bin/osascript -l JavaScript \" & quoted form of \"$target/notify.js\" & \" --settings\""
  echo "Added \"Claude Alerts\" to your Applications folder ($app)"
fi

echo "Installed in $target"
echo "New Claude Code sessions will now alert you. Try it now with:"
echo "  osascript -l JavaScript \"$target/notify.js\" --test"
