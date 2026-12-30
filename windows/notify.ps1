# Claude Alerts: a sound and a popup when a Claude Code session is waiting.
# Called by Claude Code hooks (JSON on stdin), or by hand with one of the switches.
# Keep this file ASCII: Windows PowerShell 5.1 misreads UTF-8 without a BOM.
param(
    [switch]$Settings,
    [switch]$Test,
    [string]$Sound,
    [string]$Popup,
    [string]$Finished,
    [switch]$Status
)

$ErrorActionPreference = 'Stop'
$script:Root       = $PSScriptRoot
$script:ConfigPath = Join-Path $Root 'config.json'
$script:StateDir   = Join-Path $Root 'state'
$script:SoundsDir  = Join-Path $Root 'sounds'
$script:LogPath    = Join-Path $Root 'notify.log'
$script:MaxLifeMs  = 55000   # Claude Code does not enforce timeouts on async hooks, so we do
$script:SoundBusy  = $false
$script:SlotCount  = 0
$script:Active     = New-Object System.Collections.ArrayList

# ---------------------------------------------------------------- logging

function Write-Log([string]$Where, $Err) {
    # Never pass hook input here: no prompts, commands or message text in the log.
    try {
        $text = if ($Err -is [System.Management.Automation.ErrorRecord]) {
            '{0}: {1} (line {2})' -f $Err.Exception.GetType().Name, $Err.Exception.Message, $Err.InvocationInfo.ScriptLineNumber
        } else { "$Err" }
        $text = $text -replace '\s+', ' '
        if ($text.Length -gt 500) { $text = $text.Substring(0, 500) }
        if ((Test-Path -LiteralPath $LogPath) -and (Get-Item -LiteralPath $LogPath).Length -gt 90KB) {
            $keep = Get-Content -LiteralPath $LogPath -Tail 100
            [IO.File]::WriteAllLines($LogPath, [string[]]$keep)
        }
        [IO.File]::AppendAllText($LogPath, ('{0:yyyy-MM-dd HH:mm:ss} [{1}] {2}{3}' -f (Get-Date), $Where, $text, "`r`n"))
    } catch { }
}

# ---------------------------------------------------------------- config

function New-DefaultConfig {
    [ordered]@{
        soundEnabled = $true
        popupEnabled = $true
        alertFrom    = [ordered]@{ terminal = $true; vscode = $true; desktop = $true }
        needsInput   = [ordered]@{
            enabled = $true; sound = 'C:\Windows\Media\Windows Notify System Generic.wav'
            volume = 80; repeat = 1; accentColor = '#E8833A'; popupSeconds = 10
        }
        finished     = [ordered]@{
            enabled = $true; sound = 'C:\Windows\Media\chimes.wav'
            volume = 50; repeat = 1; accentColor = '#3FA66B'; popupSeconds = 5
        }
        settingsTheme = 'auto'   # how the settings window looks
        popup        = [ordered]@{
            style = 'custom'; animation = 'slide'; animationMs = 250; position = 'bottom-right'
            size = 'medium'; theme = 'auto'; opacity = 95
        }
    }
}

# Numbers are min,max. Strings are the allowed words.
$script:Rules = @{
    volume = 0, 100; repeat = 1, 3; popupSeconds = 2, 30; animationMs = 0, 2000; opacity = 30, 100
    style     = 'custom', 'windows'
    animation = 'slide', 'fade', 'pop', 'none'
    position  = 'top-left', 'top-right', 'bottom-left', 'bottom-right', 'top-center'
    size      = 'small', 'medium', 'large'
    theme     = 'auto', 'light', 'dark'
    settingsTheme = 'auto', 'light', 'dark'
}

function Test-ConfigValue([string]$Name, $Value, $Default) {
    if ($Default -is [bool]) { return $Value -is [bool] }
    if ($Name -eq 'accentColor') { return ($Value -is [string]) -and ($Value -match '^#[0-9A-Fa-f]{6}$') }
    if ($Name -eq 'sound') { return ($Value -is [string]) -and $Value.Trim() -ne '' }
    $rule = $Rules[$Name]
    if ($Default -is [int]) {
        $isNumber = $Value -is [int] -or $Value -is [long] -or $Value -is [decimal] -or $Value -is [double]
        return $isNumber -and $Value -ge $rule[0] -and $Value -le $rule[1]
    }
    return ($Value -is [string]) -and ($rule -contains $Value)
}

# Copies valid values from $Source over the defaults in $Target. Anything bad keeps its default.
function Merge-Config($Target, $Source) {
    if ($Source -isnot [System.Management.Automation.PSCustomObject]) { return }
    foreach ($key in @($Target.Keys)) {
        $prop = $Source.PSObject.Properties[$key]
        if (-not $prop) { continue }
        if ($Target[$key] -is [System.Collections.IDictionary]) { Merge-Config $Target[$key] $prop.Value }
        elseif (Test-ConfigValue $key $prop.Value $Target[$key]) {
            $Target[$key] = if ($Target[$key] -is [int]) { [int]$prop.Value } else { $prop.Value }
        }
    }
}

function Read-Config {
    $cfg = New-DefaultConfig
    try {
        if (Test-Path -LiteralPath $ConfigPath) {
            Merge-Config $cfg ([IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json)
        }
    } catch { Write-Log 'config' 'config.json could not be read; using defaults' }
    $cfg
}

function Save-Config($Config) {
    if (Test-Path -LiteralPath $ConfigPath) {
        # Keep a copy of a file we could not parse rather than overwriting it.
        try { [void]([IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json) }
        catch { Copy-Item -LiteralPath $ConfigPath -Destination "$ConfigPath.bad" -Force }
    }
    $tmp = "$ConfigPath.$PID.tmp"
    [IO.File]::WriteAllText($tmp, ($Config | ConvertTo-Json -Depth 5))
    Move-Item -LiteralPath $tmp -Destination $ConfigPath -Force
}

function Resolve-Sound([string]$Name, [string]$Kind) {
    $default = (New-DefaultConfig)[$Kind].sound
    foreach ($candidate in $Name, $default) {
        try {
            if ($candidate -match '^[\\/]{2}') { continue }   # no network paths
            $path = if ([IO.Path]::IsPathRooted($candidate)) { $candidate } else { Join-Path $SoundsDir $candidate }
            if ($path -match '\.(wav|mp3)$' -and (Test-Path -LiteralPath $path -PathType Leaf)) { return $path }
        } catch { }
    }
    $null
}

# ---------------------------------------------------------------- sound

function Start-Sound($Kind, $Config) {
    $path = Resolve-Sound $Config[$Kind].sound $Kind
    if (-not $path) { Write-Log 'sound' 'no usable sound file'; return }
    $st = @{
        type = 'sound'; done = $false; phase = 'wait'; path = $path
        volume = $Config[$Kind].volume / 100.0; left = $Config[$Kind].repeat
        clock = [Diagnostics.Stopwatch]::StartNew()
        mutex = New-Object System.Threading.Mutex($false, 'Local\ClaudeNotifySound'); owned = $false
        opening = [Diagnostics.Stopwatch]::StartNew()
        player = $null; fallback = $null; fallbackMs = 0; opened = $false; ended = $false; failed = $false
    }
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(40)
    $timer.Tag = $st
    $timer.Add_Tick({
        $s = $this.Tag
        try { Step-Sound $s } catch { Write-Log 'sound' $_; Stop-Sound $s }
        if ($s.done) { $this.Stop() }
    })
    [void]$Active.Add($st)
    Open-Sound $st   # opening takes a second or more, so do it while waiting for our turn
    Step-Sound $st
    if (-not $st.done) { $timer.Start() }
}

function Step-Sound($s) {
    switch ($s.phase) {
        'wait' {
            # Polled, not blocking, so waiting for another session's sound never delays the popup.
            if (-not $script:SoundBusy) {
                try { $s.owned = $s.mutex.WaitOne(0) }
                catch {
                    if ($_.Exception.GetBaseException() -is [System.Threading.AbandonedMutexException]) { $s.owned = $true } else { throw }
                }
            }
            if ($s.owned) { $script:SoundBusy = $true; $s.phase = 'play'; $s.clock.Restart(); if ($s.player) { $s.player.Play() } }
            elseif ($s.clock.ElapsedMilliseconds -gt 5000) { Stop-Sound $s }
        }
        'play' {
            $ms = $s.clock.ElapsedMilliseconds
            if ($s.fallback) { $over = $ms -ge $s.fallbackMs }
            else {
                if ($s.failed -or (-not $s.opened -and $s.opening.ElapsedMilliseconds -gt 5000)) { Open-FallbackSound $s; return }
                $over = $s.ended
            }
            if ($over -or $ms -gt 10000) {
                $s.left--
                if ($s.left -le 0) { Stop-Sound $s }
                elseif ($s.fallback) { $s.fallback.Play(); $s.clock.Restart() }
                else {
                    $s.ended = $false
                    $s.player.Stop(); $s.player.Position = [TimeSpan]::Zero; $s.player.Play()
                    $s.clock.Restart()
                }
            }
        }
    }
}

function Open-Sound($s) {
    try {
        $p = New-Object System.Windows.Media.MediaPlayer
        $s.player = $p
        # These closures only set flags; the timer does the work.
        $p.Add_MediaOpened({ $s.opened = $true }.GetNewClosure())
        $p.Add_MediaEnded({ $s.ended = $true }.GetNewClosure())
        $p.Add_MediaFailed({ $s.failed = $true }.GetNewClosure())
        $p.Volume = $s.volume
        $p.Open((New-Object System.Uri($s.path)))
    } catch { Write-Log 'sound' $_; $s.failed = $true }
}

function Open-FallbackSound($s) {
    if ($s.player) { try { $s.player.Close() } catch { }; $s.player = $null }
    Write-Log 'sound' 'MediaPlayer could not play the file'
    if ($s.path -notmatch '\.wav$' -or $s.volume -le 0) { Stop-Sound $s; return }
    $bytes = [IO.File]::ReadAllBytes($s.path)
    $rate = [BitConverter]::ToInt32($bytes, 28)
    $s.fallbackMs = if ($rate -gt 0) { [Math]::Min(10000, 1000.0 * $bytes.Length / $rate) } else { 3000 }
    $s.fallback = New-Object System.Media.SoundPlayer($s.path)
    $s.fallback.Play()
    $s.clock.Restart()
}

function Stop-Sound($s) {
    $s.done = $true
    try { if ($s.player) { $s.player.Stop(); $s.player.Close() } } catch { }
    try { if ($s.fallback) { $s.fallback.Stop(); $s.fallback.Dispose() } } catch { }
    if ($s.owned) {
        $s.owned = $false; $script:SoundBusy = $false
        try { $s.mutex.ReleaseMutex() } catch { }
    }
    try { $s.mutex.Dispose() } catch { }
}

# ---------------------------------------------------------------- popup slots

# Each popup holds open a file with its screen rectangle. Windows deletes the file when the
# process ends, even if it crashes, so a slot cannot leak.
function Request-Slot($Area, [int]$Width, [int]$Height, [string]$Position) {
    $mutex = New-Object System.Threading.Mutex($false, 'Local\ClaudeNotifySlots')
    $owned = $false
    try {
        try { $owned = $mutex.WaitOne(1000) }
        catch { if ($_.Exception.GetBaseException() -is [System.Threading.AbandonedMutexException]) { $owned = $true } else { throw } }

        $taken = @()
        foreach ($f in [IO.Directory]::GetFiles($StateDir, 'slot-*.txt')) {
            try {
                # Only succeeds if nobody holds it: left over from a power cut.
                ([IO.File]::Open($f, 'Open', 'ReadWrite', 'None')).Dispose()
                [IO.File]::Delete($f); continue
            } catch { }
            try {
                $fs = New-Object IO.FileStream($f, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]'ReadWrite, Delete')
                try { $n = (New-Object IO.StreamReader($fs)).ReadToEnd().Split(',') } finally { $fs.Dispose() }
                $taken += New-Object System.Drawing.Rectangle([int]$n[0], [int]$n[1], [int]$n[2], [int]$n[3])
            } catch { }
        }

        $rect = $null
        $rows = [Math]::Max(1, [Math]::Floor($Area.Height / $Height))
        $cols = if ($Position -eq 'top-center') { 1 } else { [Math]::Max(1, [Math]::Floor($Area.Width / $Width)) }
        :search for ($c = 0; $c -lt $cols; $c++) {
            # Finer than one row per step, so popups of different sizes still pack without overlap.
            for ($dy = 0; $dy -le $Area.Height - $Height; $dy += 4) {
                $x = if ($Position -like '*-left') { $Area.Left + $c * $Width }
                     elseif ($Position -like '*-right') { $Area.Right - ($c + 1) * $Width }
                     else { $Area.Left + [int](($Area.Width - $Width) / 2) }
                $y = if ($Position -like 'top-*') { $Area.Top + $dy } else { $Area.Bottom - $Height - $dy }
                $try = New-Object System.Drawing.Rectangle($x, $y, $Width, $Height)
                $clash = $false
                foreach ($t in $taken) { if ($t.IntersectsWith($try)) { $clash = $true; break } }
                if (-not $clash) { $rect = $try; break search }
            }
        }
        if (-not $rect) { throw 'no free space on screen for another popup' }

        $script:SlotCount++
        $file = Join-Path $StateDir "slot-$PID-$SlotCount.txt"
        $hold = New-Object IO.FileStream($file, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]'Read, Delete', 256, [IO.FileOptions]::DeleteOnClose)
        $b = [Text.Encoding]::ASCII.GetBytes("$($rect.X),$($rect.Y),$($rect.Width),$($rect.Height)")
        $hold.Write($b, 0, $b.Length); $hold.Flush()
        @{ rect = $rect; hold = $hold }
    } finally {
        if ($owned) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
}

# The monitor with the window being used now; the mouse's monitor if that cannot be read.
function Get-ActiveScreen {
    try {
        $type = [System.Windows.Forms.Form].Assembly.GetType('System.Windows.Forms.UnsafeNativeMethods')
        $hwnd = $type.GetMethod('GetForegroundWindow').Invoke($null, @())
        if ($hwnd -ne [IntPtr]::Zero) { return [System.Windows.Forms.Screen]::FromHandle($hwnd) }
    } catch { }
    [System.Windows.Forms.Screen]::FromPoint([System.Windows.Forms.Cursor]::Position)
}

# ---------------------------------------------------------------- custom popup

function Get-Brush([string]$Hex) { (New-Object System.Windows.Media.BrushConverter).ConvertFromString($Hex) }

function New-Line([string]$Text, [double]$Size, [string]$Color, [string]$Weight) {
    $t = New-Object System.Windows.Controls.TextBlock
    $t.Text = $Text -replace '\s+', ' '
    $t.FontFamily = New-Object System.Windows.Media.FontFamily('Segoe UI')
    $t.FontSize = $Size; $t.FontWeight = $Weight; $t.Foreground = Get-Brush $Color
    $t.TextTrimming = 'CharacterEllipsis'; $t.TextWrapping = 'NoWrap'
    $t
}

function Show-CustomPopup($Kind, $Config, $Content) {
    $p = $Config.popup
    $dim = @{
        small  = @{ w = 290; h = 70;  title = 12.5; text = 11.5; meta = 10 }
        medium = @{ w = 350; h = 86;  title = 14.5; text = 13;   meta = 11 }
        large  = @{ w = 440; h = 110; title = 18;   text = 16;   meta = 13 }
    }[$p.size]
    $margin = 12

    $dark = $p.theme -eq 'dark'
    if ($p.theme -eq 'auto') {
        $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
        $dark = (Get-ItemProperty $key -ErrorAction SilentlyContinue).AppsUseLightTheme -eq 0
    }
    $col = if ($dark) { @{ bg = '#26272B'; edge = '#45474D'; title = '#FFFFFF'; text = '#D6D7DA'; meta = '#A3A5AB' } }
           else       { @{ bg = '#FFFFFF'; edge = '#D5D7DB'; title = '#1B1C1E'; text = '#44464B'; meta = '#6A6D74' } }

    $stack = New-Object System.Windows.Controls.StackPanel
    $stack.VerticalAlignment = 'Center'
    $stack.Margin = New-Object System.Windows.Thickness(14, 0, 14, 0)
    [void]$stack.Children.Add((New-Line $Content.title $dim.title $col.title 'SemiBold'))
    $line = New-Line $Content.text $dim.text $col.text 'Normal'
    $line.Margin = New-Object System.Windows.Thickness(0, 2, 0, 3)
    [void]$stack.Children.Add($line)
    [void]$stack.Children.Add((New-Line $Content.meta $dim.meta $col.meta 'Normal'))

    $bar = New-Object System.Windows.Controls.Border
    $bar.Width = 6; $bar.Background = Get-Brush $Config[$Kind].accentColor
    $bar.CornerRadius = New-Object System.Windows.CornerRadius(9, 0, 0, 9)
    [System.Windows.Controls.DockPanel]::SetDock($bar, 'Left')
    $dock = New-Object System.Windows.Controls.DockPanel
    [void]$dock.Children.Add($bar); [void]$dock.Children.Add($stack)

    $card = New-Object System.Windows.Controls.Border
    $card.Width = $dim.w; $card.Height = $dim.h
    $card.Background = Get-Brush $col.bg; $card.BorderBrush = Get-Brush $col.edge
    $card.BorderThickness = New-Object System.Windows.Thickness(1)
    $card.CornerRadius = New-Object System.Windows.CornerRadius(10)
    $card.Child = $dock
    $shadow = New-Object System.Windows.Media.Effects.DropShadowEffect
    $shadow.BlurRadius = 12; $shadow.ShadowDepth = 2; $shadow.Opacity = 0.35
    $card.Effect = $shadow
    $move = New-Object System.Windows.Media.TranslateTransform
    $zoom = New-Object System.Windows.Media.ScaleTransform(1, 1)
    $group = New-Object System.Windows.Media.TransformGroup
    [void]$group.Children.Add($zoom); [void]$group.Children.Add($move)
    $card.RenderTransform = $group
    $card.RenderTransformOrigin = New-Object System.Windows.Point(0.5, 0.5)
    $card.Opacity = 0
    $canvas = New-Object System.Windows.Controls.Grid   # transparent area around the card for the shadow
    [void]$canvas.Children.Add($card)

    # Screen rectangles are in pixels; WPF sizes are in units of 1/96 inch.
    $g = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
    $scale = $g.DpiX / 96.0; $g.Dispose()
    $pxW = [int][Math]::Ceiling(($dim.w + 2 * $margin) * $scale)
    $pxH = [int][Math]::Ceiling(($dim.h + 2 * $margin) * $scale)
    $slot = Request-Slot (Get-ActiveScreen).WorkingArea $pxW $pxH $p.position

    $source = $null
    try {
        # A bare HwndSource instead of a Window, so the no-activate style is there from creation
        # and the popup never gets a chance to take focus.
        $hp = New-Object System.Windows.Interop.HwndSourceParameters('Claude Alerts')
        $hp.WindowStyle = [int]0x90000000            # WS_POPUP | WS_VISIBLE
        $hp.ExtendedWindowStyle = 0x08000088         # NOACTIVATE | TOOLWINDOW | TOPMOST
        $hp.UsesPerPixelOpacity = $true
        $hp.SetPosition($slot.rect.X, $slot.rect.Y)
        $hp.SetSize($pxW, $pxH)
        $source = New-Object System.Windows.Interop.HwndSource($hp)
        $source.RootVisual = $canvas

        $anim = $p.animation
        if (-not [System.Windows.SystemParameters]::ClientAreaAnimation -or $p.animationMs -eq 0) { $anim = 'none' }
        $st = @{
            type = 'popup'; done = $false; phase = 'show'; source = $source; slot = $slot
            card = $card; move = $move; zoom = $zoom; anim = $anim; ms = $p.animationMs
            opacity = $p.opacity / 100.0; click = $false
            offX = $(if ($p.position -like '*-right') { $dim.w + 2 * $margin } elseif ($p.position -like '*-left') { -($dim.w + 2 * $margin) } else { 0 })
            offY = $(if ($p.position -eq 'top-center') { -($dim.h + 2 * $margin) } else { 0 })
            left = 1000.0 * $Config[$Kind].popupSeconds
            clock = [Diagnostics.Stopwatch]::StartNew(); life = [Diagnostics.Stopwatch]::StartNew()
        }
        $card.Add_MouseLeftButtonUp({ $st.click = $true }.GetNewClosure())
        Start-PopupAnimation $st $true
        $timer = New-Object System.Windows.Threading.DispatcherTimer
        $timer.Interval = [TimeSpan]::FromMilliseconds(40)
        $timer.Tag = $st
        $timer.Add_Tick({
            $s = $this.Tag
            try { Step-Popup $s } catch { Write-Log 'popup' $_; Close-Popup $s }
            if ($s.done) { $this.Stop() }
        })
        [void]$Active.Add($st)
        $timer.Start()
    } catch {
        if ($source) { $source.Dispose() }
        $slot.hold.Dispose()
        throw
    }
}

function Start-PopupAnimation($s, [bool]$In) {
    $run = {
        param($target, $property, [double]$from, [double]$to)
        $a = New-Object System.Windows.Media.Animation.DoubleAnimation($from, $to, (New-Object System.Windows.Duration([TimeSpan]::FromMilliseconds($s.ms))))
        $ease = New-Object System.Windows.Media.Animation.CubicEase
        $ease.EasingMode = if ($In) { 'EaseOut' } else { 'EaseIn' }
        $a.EasingFunction = $ease
        $target.BeginAnimation($property, $a)
    }
    $go = { param($t, $prop, $hidden, $shown) if ($In) { & $run $t $prop $hidden $shown } else { & $run $t $prop $shown $hidden } }
    if ($s.anim -eq 'none') { $s.card.Opacity = $(if ($In) { $s.opacity } else { 0 }); return }
    & $go $s.card ([System.Windows.UIElement]::OpacityProperty) 0 $s.opacity
    if ($s.anim -eq 'slide') {
        & $go $s.move ([System.Windows.Media.TranslateTransform]::XProperty) $s.offX 0
        & $go $s.move ([System.Windows.Media.TranslateTransform]::YProperty) $s.offY 0
    } elseif ($s.anim -eq 'pop') {
        & $go $s.zoom ([System.Windows.Media.ScaleTransform]::ScaleXProperty) 0.7 1
        & $go $s.zoom ([System.Windows.Media.ScaleTransform]::ScaleYProperty) 0.7 1
    }
}

function Step-Popup($s) {
    $elapsed = $s.clock.Elapsed.TotalMilliseconds
    $s.clock.Restart()
    if ($s.phase -eq 'show') {
        if (-not $s.card.IsMouseOver) { $s.left -= $elapsed }
        if ($s.click -or $s.left -le 0 -or $s.life.ElapsedMilliseconds -gt ($MaxLifeMs - 3000)) {
            $s.phase = 'hide'
            $s.left = if ($s.anim -eq 'none') { 0 } else { $s.ms + 40 }
            Start-PopupAnimation $s $false
        }
    } else {
        $s.left -= $elapsed
        if ($s.left -le 0) { Close-Popup $s }
    }
}

function Close-Popup($s) {
    $s.done = $true
    try { $s.source.Dispose() } catch { Write-Log 'popup' $_ }
    try { $s.slot.hold.Dispose() } catch { }
}

# ---------------------------------------------------------------- Windows notification

function Show-WindowsPopup($Content) {
    [void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
    [void][Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom, ContentType = WindowsRuntime]
    $esc = { param($t) [Security.SecurityElement]::Escape(($t -replace '[\x00-\x1F]', ' ')) }
    $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
    $xml.LoadXml(('<toast><visual><binding template="ToastGeneric"><text>{0}</text><text>{1}</text><text>{2}</text></binding></visual><audio silent="true"/></toast>' -f
        (& $esc $Content.title), (& $esc $Content.text), (& $esc $Content.meta)))
    $appId = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
    [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($appId).Show((New-Object Windows.UI.Notifications.ToastNotification($xml)))
}

# ---------------------------------------------------------------- alerts

function Import-Ui {
    Add-Type -AssemblyName PresentationCore, PresentationFramework, WindowsBase, System.Windows.Forms, System.Drawing
}

# Starts the sound and the popup. Both then run from timers; call Wait-Alerts to let them finish.
function Start-Alert($Kind, $Config, $Content, [bool]$WithSound, [bool]$WithPopup) {
    if ($WithSound) { try { Start-Sound $Kind $Config } catch { Write-Log 'sound' $_ } }
    if ($WithPopup) {
        $useWindows = $Config.popup.style -eq 'windows'
        if (-not $useWindows) {
            try { Show-CustomPopup $Kind $Config $Content } catch { Write-Log 'popup' $_; $useWindows = $true }
        }
        if ($useWindows) { try { Show-WindowsPopup $Content } catch { Write-Log 'windows-popup' $_ } }
    }
}

# Runs the UI until every alert is done, or for at most $MaxMs.
function Wait-Alerts([int]$MaxMs) {
    $wait = @{ frame = New-Object System.Windows.Threading.DispatcherFrame; clock = [Diagnostics.Stopwatch]::StartNew(); max = $MaxMs }
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(50)
    $timer.Tag = $wait
    $timer.Add_Tick({
        $w = $this.Tag
        $busy = $false
        foreach ($a in $script:Active) { if (-not $a.done) { $busy = $true } }
        if (-not $busy -or $w.clock.ElapsedMilliseconds -ge $w.max) { $this.Stop(); $w.frame.Continue = $false }
    })
    $timer.Start()
    [System.Windows.Threading.Dispatcher]::PushFrame($wait.frame)
}

# ---------------------------------------------------------------- hook handling

function Get-Place {
    switch -Wildcard ("$env:CLAUDE_CODE_ENTRYPOINT") {
        'claude-desktop*' { return 'desktop' }
        'claude-vscode*'  { return 'vscode' }
    }
    if ($env:TERM_PROGRAM -eq 'vscode') { return 'vscode' }
    if ($env:CLAUDE_CODE_ENTRYPOINT -eq 'cli') { return 'terminal' }
    'unknown'
}

function New-Content($Kind, [string]$Cwd, [string]$Text, [string]$Place, [string]$SessionId) {
    $folder = ($Cwd -replace '[\\/]+$', '' -split '[\\/]')[-1]
    if (-not $folder) { $folder = 'Claude' }
    $label = @{ terminal = 'Terminal'; vscode = 'VS Code'; desktop = 'Desktop app'; unknown = 'Claude Code' }[$Place]
    $id = $SessionId.Substring(0, [Math]::Min(4, $SessionId.Length))
    if ($Text.Length -gt 200) { $Text = $Text.Substring(0, 200) }
    @{
        title = $folder + $(if ($Kind -eq 'finished') { ' is finished' } else { ' needs you' })
        text  = $Text
        meta  = $(if ($id) { "$label $([char]0x00B7) $id" } else { $label })
    }
}

function Invoke-Hook {
    $reader = New-Object IO.StreamReader([Console]::OpenStandardInput(), (New-Object Text.UTF8Encoding($false)))
    $read = $reader.ReadToEndAsync()
    if (-not $read.Wait(5000)) { Write-Log 'hook' 'timed out reading stdin'; return }
    # Parse errors quote the input, so log only that it happened.
    try { $in = $read.Result.TrimStart([char]0xFEFF) | ConvertFrom-Json } catch { Write-Log 'hook' 'stdin was not valid JSON'; return }
    if (-not $in) { Write-Log 'hook' 'stdin was empty'; return }

    $event = "$($in.hook_event_name)"; $session = "$($in.session_id)"; $tool = "$($in.tool_name)"
    $text = "$($in.message)"
    $kind = 'needsInput'
    switch ($event) {
        'Stop' {
            $kind = 'finished'
            foreach ($t in @($in.background_tasks)) {
                if ($t -and $t.type -eq 'subagent' -and $t.status -match '^(running|in_progress|pending|queued)$') { return }
            }
            if (-not $text) { $text = 'Waiting for your next message' }
        }
        'Notification' {
            if ("$($in.notification_type)" -notin 'permission_prompt', 'elicitation_dialog', 'elicitation_url_dialog', 'agent_needs_input') { return }
            if (-not $text) { $text = 'Claude needs your input' }
        }
        'PreToolUse' {
            if (-not $text) { $text = if ($tool -eq 'ExitPlanMode') { 'Claude has a plan for you to approve' } else { 'Claude has a question' } }
        }
        'PermissionRequest' {
            if ($tool -in 'AskUserQuestion', 'ExitPlanMode') { return }   # PreToolUse already alerted
            if (-not $text) { $text = 'Claude needs your permission' }
        }
        default { return }
    }

    $cfg = Read-Config
    $place = Get-Place
    if (-not $cfg[$kind].enabled) { return }
    if ($place -ne 'unknown' -and -not $cfg.alertFrom[$place]) { return }

    # One question must not alert twice: PreToolUse now, then permission_prompt 6 seconds later.
    $safeId = $session -replace '[^A-Za-z0-9_-]', ''
    if ($safeId) {
        $stamp = Join-Path $StateDir "last-$safeId.txt"
        try {
            if ($event -in 'PreToolUse', 'PermissionRequest') {
                [IO.File]::WriteAllText($stamp, '')
                Get-ChildItem -LiteralPath $StateDir -Filter 'last-*.txt' |
                    Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-1) } | Remove-Item -Force -ErrorAction SilentlyContinue
            } elseif ($in.notification_type -eq 'permission_prompt' -and (Test-Path -LiteralPath $stamp)) {
                if (((Get-Date) - (Get-Item -LiteralPath $stamp).LastWriteTime).TotalSeconds -lt 15) { return }
            }
        } catch { Write-Log 'dedupe' $_ }
    }

    if (-not $cfg.soundEnabled -and -not $cfg.popupEnabled) { return }
    Import-Ui
    Start-Alert $kind $cfg (New-Content $kind "$($in.cwd)" $text $place $session) $cfg.soundEnabled $cfg.popupEnabled
    Wait-Alerts $MaxLifeMs
}

# ---------------------------------------------------------------- commands

function Invoke-Test {
    $cfg = Read-Config
    Import-Ui
    $place = Get-Place
    # Plays both kinds even if one is switched off, so the test always shows what they look like.
    Start-Alert 'needsInput' $cfg (New-Content 'needsInput' 'C:\my-project' 'Claude has a question' $place 'a3f9') $true $true
    Wait-Alerts 2500
    Start-Alert 'finished' $cfg (New-Content 'finished' 'C:\other-project' 'Waiting for your next message' $place 'b7c2') $true $true
    Wait-Alerts $MaxLifeMs
}

function Show-Status {
    $cfg = Read-Config
    $w = { param($b) if ($b) { 'on' } else { 'off' } }
    "Sound        $(& $w $cfg.soundEnabled)"
    "Popup        $(& $w $cfg.popupEnabled)  ($($cfg.popup.style), $($cfg.popup.animation), $($cfg.popup.position), $($cfg.popup.size), $($cfg.popup.theme))"
    "Needs input  $(& $w $cfg.needsInput.enabled)  $($cfg.needsInput.sound)  volume $($cfg.needsInput.volume)"
    "Finished     $(& $w $cfg.finished.enabled)  $($cfg.finished.sound)  volume $($cfg.finished.volume)"
    "Alerts from  terminal $(& $w $cfg.alertFrom.terminal), VS Code $(& $w $cfg.alertFrom.vscode), desktop $(& $w $cfg.alertFrom.desktop)"
}

function Set-Switch([string]$Name, [string]$Value) {
    if ($Value -notin 'on', 'off') { "Use: notify.ps1 -$Name on|off"; return }
    $cfg = Read-Config
    $on = $Value -eq 'on'
    switch ($Name) {
        'Sound'    { $cfg.soundEnabled = $on }
        'Popup'    { $cfg.popupEnabled = $on }
        'Finished' { $cfg.finished.enabled = $on }
    }
    Save-Config $cfg
    "$Name is $($Value.ToLower())"
}

# ---------------------------------------------------------------- entry point

$isCommand = $PSBoundParameters.Count -gt 0
try {
    foreach ($d in $StateDir, $SoundsDir) { if (-not (Test-Path -LiteralPath $d)) { [void](New-Item -ItemType Directory -Path $d -Force) } }
    if ($isCommand) {
        foreach ($name in 'Sound', 'Popup', 'Finished') {
            if ($PSBoundParameters.ContainsKey($name)) { Set-Switch $name $PSBoundParameters[$name] }
        }
        if ($Status) { Show-Status }
        if ($Test) { Invoke-Test }
        if ($Settings) {
            $ui = Join-Path $Root 'settings.ps1'
            if (Test-Path -LiteralPath $ui) { . $ui } else { 'The settings window is not installed yet.' }
        }
    }
    elseif ([Console]::IsInputRedirected) { [void](Invoke-Hook) }
    else { 'Use: notify.ps1 -Settings | -Test | -Status | -Sound on|off | -Popup on|off | -Finished on|off' }
} catch {
    Write-Log 'main' $_
    if ($isCommand) { "Something went wrong; see $LogPath" }
}
exit 0
