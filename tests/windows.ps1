# End-to-end test for Windows. Works in a temporary folder; your own install is not touched.
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$home2 = Join-Path ([IO.Path]::GetTempPath()) "claude notify test $PID"
$utf8 = New-Object Text.UTF8Encoding($false)
$script:Failed = 0
function Check([string]$Name, [bool]$Ok) { if (-not $Ok) { $script:Failed++ }; '{0} {1}' -f $(if ($Ok) { 'ok  ' } else { 'FAIL' }), $Name }
function Install([string[]]$More) { powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$repo\install.ps1" -NoShortcut @More; $script:Code = $LASTEXITCODE }
[void](New-Item -ItemType Directory $home2)
$env:CLAUDE_CONFIG_DIR = $home2
$set = "$home2\settings.json"; $app = "$home2\claude-notify"

try {
    # ---- installer
    $nonAscii = "caf$([char]0xE9)"
    $original = '{"model":"opus","note":"' + $nonAscii + ' <&> \u0027","one":["a"],"none":[],"hooks":{"Stop":[{"hooks":[{"type":"command","command":"echo hi"}]}]}}'
    [IO.File]::WriteAllText($set, $original, $utf8)
    [void](Install); Check 'install succeeds' ($Code -eq 0)
    $s = [IO.File]::ReadAllText($set) | ConvertFrom-Json
    Check 'three events hooked, existing hook kept first' ($s.hooks.Notification.Count -eq 1 -and $s.hooks.PreToolUse.Count -eq 1 -and $s.hooks.Stop.Count -eq 2 -and $s.hooks.Stop[0].hooks[0].command -eq 'echo hi')
    Check 'hook points at the installed script' (Test-Path -LiteralPath $s.hooks.Stop[1].hooks[0].args[-1])
    Check 'backup matches the original' ([IO.File]::ReadAllText(@(Get-ChildItem "$set.backup-*")[0].FullName) -ceq $original)
    $hash = (Get-FileHash $set).Hash
    [void](Install); Check 'second install changes nothing' ((Get-FileHash $set).Hash -eq $hash -and @(Get-ChildItem "$set.backup-*").Count -eq 1)

    # ---- events
    [IO.File]::WriteAllText("$app\config.json", '{"soundEnabled":false,"needsInput":{"popupSeconds":3},"finished":{"popupSeconds":3},"popup":{"animation":"none","size":7},"alertFrom":{"desktop":false}}', $utf8)
    $ask = '{"hook_event_name":"PreToolUse","tool_name":"AskUserQuestion","session_id":"dup","cwd":"C:\\demo"}'
    $prompt = '{"hook_event_name":"Notification","notification_type":"permission_prompt","session_id":"SID","cwd":"C:\\demo","message":"TOPSECRET"}'
    $stop = '{"hook_event_name":"Stop","session_id":"SID","cwd":"C:\\demo","background_tasks":[BG]}'
    $rounds = @(
        @(  @('question alerts', 'cli', $ask, $true),
            @('permission prompt alerts', 'cli', $prompt.Replace('SID', 'one'), $true),
            @('finished alerts', 'claude-vscode', $stop.Replace('BG', ''), $true),
            @('turned-off place stays quiet', 'claude-desktop', $prompt.Replace('SID', 'two'), $false)),
        @(  @('same question does not alert twice', 'cli', $prompt.Replace('SID', 'dup'), $false),
            @('busy subagent stays quiet', 'cli', $stop.Replace('BG', '{"type":"subagent","status":"running"}'), $false),
            @('idle prompt stays quiet', 'cli', $prompt.Replace('permission_prompt', 'idle_prompt'), $false),
            @('bad input is survived', 'cli', 'TOPSECRET {', $false))
    )
    foreach ($round in $rounds) {
        $runs = foreach ($c in $round) {
            $i = New-Object Diagnostics.ProcessStartInfo('powershell.exe', "-NoProfile -STA -ExecutionPolicy Bypass -File `"$app\notify.ps1`"")
            $i.UseShellExecute = $false; $i.CreateNoWindow = $true
            $i.RedirectStandardInput = $true; $i.RedirectStandardOutput = $true; $i.RedirectStandardError = $true
            $i.EnvironmentVariables['CLAUDE_CODE_ENTRYPOINT'] = $c[1]; $i.EnvironmentVariables['TERM_PROGRAM'] = ''
            $p = [Diagnostics.Process]::Start($i)
            $p.StandardInput.Write($c[2]); $p.StandardInput.Close()
            @{ case = $c; p = $p; seen = $false }
        }
        $clock = [Diagnostics.Stopwatch]::StartNew()
        while (@($runs | Where-Object { -not $_.p.HasExited }).Count -and $clock.Elapsed.TotalSeconds -lt 40) {
            foreach ($r in $runs) { if (@(Get-ChildItem "$app\state" -Filter "slot-$($r.p.Id)-*").Count) { $r.seen = $true } }
            Start-Sleep -Milliseconds 50
        }
        foreach ($r in $runs) {
            if (-not $r.p.HasExited) { $r.p.Kill(); Check "$($r.case[0]) (timed out)" $false; continue }
            $out = $r.p.StandardOutput.ReadToEnd() + $r.p.StandardError.ReadToEnd()
            Check $r.case[0] ($r.p.ExitCode -eq 0 -and $out -eq '' -and $r.seen -eq $r.case[3])
        }
    }
    $log = @(Get-Content "$app\notify.log")
    Check 'log has only the bad input, without its text' ($log.Count -eq 1 -and $log[0] -notmatch 'TOPSECRET')
    if ($log.Count -ne 1) { $log }
    Check 'no popup slots left behind' (-not @(Get-ChildItem "$app\state" -Filter 'slot-*').Count)

    # ---- uninstall
    [IO.File]::WriteAllText("$app\sounds\mine.wav", 'x')
    [void](Install '-Uninstall'); Check 'uninstall succeeds' ($Code -eq 0)
    $squash = { param($t) $t | ConvertFrom-Json | ConvertTo-Json -Depth 20 -Compress }
    Check 'settings are back to the original' ((& $squash ([IO.File]::ReadAllText($set))) -ceq (& $squash $original))
    Check 'only your own sounds are kept' ((@(Get-ChildItem $app -Recurse -File).Name -join ',') -eq 'mine.wav')
    [IO.File]::WriteAllText($set, '{ broken', $utf8)
    [void](Install); Check 'broken settings are refused and left alone' ($Code -eq 1 -and [IO.File]::ReadAllText($set) -eq '{ broken')
} finally { Remove-Item -LiteralPath $home2 -Recurse -Force -ErrorAction SilentlyContinue }

"$Failed failed"
exit [int]($Failed -gt 0)
