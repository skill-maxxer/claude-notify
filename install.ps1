# Installs Claude Alerts on Windows, or removes it with -Uninstall.
# Safe to run again: it updates the scripts and never adds a second copy of the hooks.
# Keep this file ASCII: Windows PowerShell 5.1 misreads UTF-8 without a BOM.
param(
    [switch]$Uninstall,
    [switch]$NoShortcut
)

$ErrorActionPreference = 'Stop'
$claudeDir = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $env:USERPROFILE '.claude' }
$claudeDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($claudeDir)
$target    = Join-Path $claudeDir 'claude-notify'
$settings  = Join-Path $claudeDir 'settings.json'
$shortcut  = Join-Path ([Environment]::GetFolderPath('Programs')) 'Claude Alerts.lnk'
$utf8      = New-Object System.Text.UTF8Encoding($false)

function New-HookEntry([string]$Matcher) {
    $entry = [ordered]@{}
    if ($Matcher) { $entry.matcher = $Matcher }
    $entry.hooks = @([pscustomobject][ordered]@{
        type    = 'command'
        command = 'powershell.exe'
        args    = @('-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', ((Join-Path $target 'notify.ps1') -replace '\\', '/'))
        async   = $true
        timeout = 60
    })
    [pscustomobject]$entry
}

function Test-OurHook($Hook) { ("$($Hook.command) $($Hook.args -join ' ')" -replace '\\', '/') -like '*/claude-notify/notify.ps1*' }

# Removes our hooks and anything that becomes empty as a result. Everything else stays.
function Remove-OurHooks($Config) {
    if (-not $Config.PSObject.Properties['hooks'] -or -not $Config.hooks) { return }
    $touched = $false
    foreach ($event in @($Config.hooks.PSObject.Properties.Name)) {
        $before = @($Config.hooks.$event)
        if (-not @($before | ForEach-Object { $_.hooks } | Where-Object { $_ -and (Test-OurHook $_) }).Count) { continue }
        $touched = $true
        $after = @(foreach ($entry in $before) {
            if (-not $entry.hooks) { $entry; continue }
            $kept = @($entry.hooks | Where-Object { -not (Test-OurHook $_) })
            if ($kept.Count) { $entry.hooks = $kept; $entry }
        })
        if ($after.Count) { $Config.hooks.$event = $after } else { $Config.hooks.PSObject.Properties.Remove($event) }
    }
    if ($touched -and -not @($Config.hooks.PSObject.Properties).Count) { $Config.PSObject.Properties.Remove('hooks') }
}

function ConvertTo-Text($Config) { $Config | ConvertTo-Json -Depth 100 }

function Update-Settings([bool]$Add) {
    $exists = Test-Path -LiteralPath $settings
    if (-not $exists -and -not $Add) { return }
    $raw = if ($exists) { [IO.File]::ReadAllText($settings) } else { '{}' }
    if (-not $raw.Trim()) { $raw = '{}' }
    try { $config = $raw | ConvertFrom-Json } catch { throw "$settings is not valid JSON, so nothing was changed. Fix it and run this again." }
    if ($config -isnot [System.Management.Automation.PSCustomObject]) { throw "$settings does not contain a JSON object, so nothing was changed." }
    $original = ConvertTo-Text $config

    Remove-OurHooks $config
    $others = ConvertTo-Text $config
    if ($Add) {
        if (-not $config.PSObject.Properties['hooks'] -or -not $config.hooks) {
            $config | Add-Member -NotePropertyName hooks -NotePropertyValue ([pscustomobject]@{}) -Force
        }
        $wanted = [ordered]@{
            Notification = 'permission_prompt|elicitation_dialog|elicitation_url_dialog|agent_needs_input'
            PreToolUse   = 'AskUserQuestion|ExitPlanMode'
            Stop         = ''
        }
        foreach ($event in $wanted.Keys) {
            $entry = New-HookEntry $wanted[$event]
            if ($config.hooks.PSObject.Properties[$event]) { $config.hooks.$event = @($config.hooks.$event) + $entry }
            else { $config.hooks | Add-Member -NotePropertyName $event -NotePropertyValue @($entry) }
        }
    }
    $text = ConvertTo-Text $config
    if ($exists -and $text -eq $original) { 'Claude settings were already up to date.'; return }

    # Read the new text back and take our hooks out again: what is left must be what was there before.
    $check = $text | ConvertFrom-Json
    Remove-OurHooks $check
    if ((ConvertTo-Text $check) -ne $others) {
        if (-not ($others -match '"hooks":\s*\{\s*\}')) { throw "Merging the hooks would have altered other settings, so $settings was left alone." }
    }
    if ($exists) {
        $backup = "$settings.backup-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
        Copy-Item -LiteralPath $settings -Destination $backup
        "Backed up your Claude settings to $backup"
    }
    $tmp = "$settings.$PID.tmp"
    [IO.File]::WriteAllText($tmp, $text, $utf8)
    Move-Item -LiteralPath $tmp -Destination $settings -Force
    if ($Add) { 'Added the alert hooks to your Claude settings.' } else { 'Removed the alert hooks from your Claude settings.' }
}

try {
    if ($env:OS -ne 'Windows_NT') { throw 'This installer is for Windows. On a Mac, run: bash install.sh' }

    if ($Uninstall) {
        Update-Settings $false
        if (-not $NoShortcut -and (Test-Path -LiteralPath $shortcut)) { Remove-Item -LiteralPath $shortcut }
        if (Test-Path -LiteralPath $target) {
            foreach ($name in 'notify.ps1', 'settings.ps1', 'config.json', 'config.json.bad', 'notify.log', 'state') {
                $path = Join-Path $target $name
                if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Recurse -Force }
            }
            $sounds = Join-Path $target 'sounds'
            if ((Test-Path -LiteralPath $sounds) -and -not @(Get-ChildItem -LiteralPath $sounds -Force).Count) { Remove-Item -LiteralPath $sounds }
            if (@(Get-ChildItem -LiteralPath $target -Force).Count) { "Kept your own files in $target" }
            else { Remove-Item -LiteralPath $target }
        }
        'Claude Alerts is uninstalled.'
        exit 0
    }

    foreach ($dir in $target, (Join-Path $target 'sounds'), (Join-Path $target 'state')) {
        if (-not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
    }
    foreach ($name in 'notify.ps1', 'settings.ps1') {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot "windows\$name") -Destination $target -Force
        Unblock-File -LiteralPath (Join-Path $target $name)
    }
    Update-Settings $true

    if (-not $NoShortcut) {
        $link = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcut)
        # conhost --headless runs PowerShell without showing a console window
        $link.TargetPath = "$env:WINDIR\System32\conhost.exe"
        $link.Arguments = '--headless powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "' + (Join-Path $target 'notify.ps1') + '" -Settings'
        $link.WorkingDirectory = $target
        $link.IconLocation = "$env:WINDIR\System32\mmsys.cpl,0"
        $link.Description = 'Choose the sounds and popups for Claude Code'
        $link.Save()
        'Added "Claude Alerts" to the Start menu.'
    }
    "Installed in $target"
    'New Claude Code sessions will now alert you. Open "Claude Alerts" from the Start menu to change how.'
    exit 0
} catch {
    "Stopped: $($_.Exception.Message)"
    exit 1
}
