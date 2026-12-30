# claude-notify

Hear a sound and see a small popup when [Claude Code](https://code.claude.com) is waiting for you. It is useful when you run several sessions at once, or when your laptop is on mute.

**Windows**

![Two popups on Windows: one session needs you, another is finished](docs/popups.png)

**Mac**

![A popup on a Mac, above the Dock: a session needs you](docs/popup-mac.png)

- **Two kinds of alert:** Claude needs you (a permission prompt, a question or a plan to approve), and Claude is finished.
- **Every project, one setup:** it covers the terminal, the VS Code extension and the Code tab in the Claude desktop app.
- **Yours to change:** sounds, volume, colors, position, size, animation and theme.
- **Out of the way:** popups never take the keyboard from what you are typing. Popups from several sessions stack, and their sounds queue.
- **Light:** no background app, no extra software to install and no network calls.

This is an unofficial project. It is not made or endorsed by Anthropic.

## Install

You need Claude Code. Download this repository (**Code > Download ZIP**, then unzip it) or clone it, and open a terminal in its folder.

**Windows 10 or 11**

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```

**macOS**

```bash
bash install.sh
```

> The Mac version is new and has had much less testing than the Windows one. Please open an issue if something looks wrong.

The installer copies the scripts to `~/.claude/claude-notify`, backs up your Claude `settings.json`, and adds three hooks to it. Your other settings and hooks stay as they are. Start a new Claude Code session afterwards. To update, download the new version and run the installer again; your choices are kept.

## Change how it alerts you

Open **Claude Alerts** from the Start menu on Windows, or from your Applications folder on a Mac. Changes apply from the next alert. You do not need to keep it open.

![The settings window on Windows in its dark theme](docs/settings.png)

The window has a light and a dark theme. Pick one at the top, or leave it on Auto to follow Windows.

![The same window in its light theme](docs/settings-light.png)

On a Mac the same settings appear as a list.

To use your own sound, choose it there, or put the file in `~/.claude/claude-notify/sounds`. Windows accepts `.wav` and `.mp3`. A Mac also accepts `.aiff`, `.m4a` and `.caf`.

### Commands

On Windows, run these in PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File "$HOME\.claude\claude-notify\notify.ps1" -Test
```

On a Mac:

```bash
osascript -l JavaScript ~/.claude/claude-notify/notify.js --test
```

| Windows | Mac | What it does |
|---|---|---|
| `-Test` | `--test` | Plays both sounds and shows both popups |
| `-Settings` | `--settings` | Opens the settings |
| `-Status` | `--status` | Shows what is on and off |
| `-Sound on\|off` | `--sound on\|off` | Turns the sound on or off |
| `-Popup on\|off` | `--popup on\|off` | Turns the popup on or off |
| `-Finished on\|off` | `--finished on\|off` | Turns "finished" alerts on or off |

### config.json

Your choices are saved in `~/.claude/claude-notify/config.json`, which appears the first time you save. Anything missing or invalid falls back to its default. Two settings can only be changed there: `opacity` (30 to 100) and `animationMs` (0 to 2000), both under `popup`.

## What it does not cover

- Claude Code running in the cloud, over SSH or inside WSL, because those do not read this computer's settings
- Ordinary chats in the Claude app or on claude.ai

## If an alert does not appear

1. Run the test command above. If that works, start a new Claude Code session and check that `/hooks` lists `Notification`, `PreToolUse` and `Stop`.
2. Look in `~/.claude/claude-notify/notify.log`. It holds errors only, never your prompts or Claude's messages.
3. On Windows, an app in exclusive full screen can cover the popup.
4. If you chose the Windows or macOS notification style, check that Do Not Disturb or Focus is off and that notifications are allowed for Windows PowerShell or Script Editor.

Permission alerts arrive about 6 seconds after Claude asks, because that is when Claude Code sends them.

## Uninstall

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -Uninstall
```

```bash
bash install.sh --uninstall
```

This removes the hooks, the scripts and your saved choices. It keeps any sounds you added.

## How it works

Claude Code runs [hooks](https://code.claude.com/docs/en/hooks) when certain things happen. The installer adds one for each of `Notification`, `PreToolUse` (only for questions and plans) and `Stop`. Each starts a short script in the background that shows the alert and exits. The script never approves, blocks or changes anything Claude does.

- `windows/` uses the Windows PowerShell and WPF that come with Windows.
- `mac/` uses the `osascript` and AppKit that come with macOS.

The place shown in the popup comes partly from `CLAUDE_CODE_ENTRYPOINT`, which Claude Code does not document. If that changes, alerts still appear, but the place and the per-place switches may be wrong.

### Tests

The tests use a temporary folder and leave your own install alone. They show a few popups while they run.

```bash
node --test tests/logic.test.js
bash tests/mac.sh
```

```powershell
powershell -ExecutionPolicy Bypass -File tests\windows.ps1
```

## License

[MIT](LICENSE)
