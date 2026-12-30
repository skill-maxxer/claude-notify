# The settings window. Loaded by "notify.ps1 -Settings", which provides the config and alert functions.
# Keep this file ASCII: Windows PowerShell 5.1 misreads UTF-8 without a BOM.

Import-Ui

function Get-KindXaml([string]$Id, [string]$Title) {
@"
<GroupBox Header="$Title" Margin="4" Padding="8">
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="92"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <Grid.RowDefinitions><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/></Grid.RowDefinitions>
    <CheckBox x:Name="${Id}Enabled" Content="Alert me" Grid.ColumnSpan="3"/>
    <Label Content="Sound" Grid.Row="1"/>
    <ComboBox x:Name="${Id}Sound" Grid.Row="1" Grid.Column="1" AutomationProperties.Name="$Title sound"/>
    <Button x:Name="${Id}Browse" Content="Browse..." Grid.Row="1" Grid.Column="2" Margin="6,4,0,4"/>
    <Label Content="Volume" Grid.Row="2"/>
    <Slider x:Name="${Id}Volume" Grid.Row="2" Grid.Column="1" Maximum="100" SmallChange="1" LargeChange="10" IsSnapToTickEnabled="True" TickFrequency="1" AutomationProperties.Name="$Title volume"/>
    <TextBlock Text="{Binding Value, ElementName=${Id}Volume, StringFormat={}{0:0}%}" Grid.Row="2" Grid.Column="2" Margin="6,0,0,0" MinWidth="36"/>
    <Label Content="Play" Grid.Row="3"/>
    <ComboBox x:Name="${Id}Repeat" Grid.Row="3" Grid.Column="1" AutomationProperties.Name="$Title repeat"/>
    <Label Content="Color" Grid.Row="4"/>
    <Button x:Name="${Id}Color" Grid.Row="4" Grid.Column="1" ToolTip="Choose a color" AutomationProperties.Name="$Title color">
      <Border x:Name="${Id}Swatch" Width="120" Height="14" CornerRadius="3"/>
    </Button>
    <Label Content="On screen" Grid.Row="5"/>
    <Slider x:Name="${Id}Seconds" Grid.Row="5" Grid.Column="1" Minimum="2" Maximum="30" SmallChange="1" LargeChange="5" IsSnapToTickEnabled="True" TickFrequency="1" AutomationProperties.Name="$Title seconds on screen"/>
    <TextBlock Text="{Binding Value, ElementName=${Id}Seconds, StringFormat={}{0:0} s}" Grid.Row="5" Grid.Column="2" Margin="6,0,0,0" MinWidth="36"/>
    <Button x:Name="${Id}Preview" Content="Preview" Grid.Row="6" Grid.ColumnSpan="3" Margin="0,8,0,0"/>
  </Grid>
</GroupBox>
"@
}

$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Claude Alerts" Width="720" SizeToContent="Height" ResizeMode="CanMinimize" WindowStartupLocation="CenterScreen"
        FontFamily="Segoe UI" FontSize="13" Background="#F6F6F7">
  <Window.Resources>
    <Style TargetType="Button"><Setter Property="Padding" Value="12,4"/><Setter Property="Margin" Value="0,4"/></Style>
    <Style TargetType="ComboBox"><Setter Property="Margin" Value="0,4"/><Setter Property="VerticalContentAlignment" Value="Center"/></Style>
    <Style TargetType="CheckBox"><Setter Property="Margin" Value="0,4,20,4"/><Setter Property="VerticalContentAlignment" Value="Center"/></Style>
    <Style TargetType="Label"><Setter Property="Padding" Value="0,4"/><Setter Property="VerticalAlignment" Value="Center"/></Style>
    <Style TargetType="Slider"><Setter Property="VerticalAlignment" Value="Center"/></Style>
    <Style TargetType="TextBlock"><Setter Property="VerticalAlignment" Value="Center"/></Style>
  </Window.Resources>
  <StackPanel Margin="10">
    <GroupBox Header="Alerts" Margin="4" Padding="8">
      <StackPanel>
        <StackPanel Orientation="Horizontal">
          <CheckBox x:Name="SoundOn" Content="Play a sound"/><CheckBox x:Name="PopupOn" Content="Show a popup"/>
        </StackPanel>
        <StackPanel Orientation="Horizontal">
          <TextBlock Text="Alert me from:" Margin="0,0,12,0"/>
          <CheckBox x:Name="FromTerminal" Content="Terminal"/><CheckBox x:Name="FromVscode" Content="VS Code"/><CheckBox x:Name="FromDesktop" Content="Desktop app"/>
        </StackPanel>
      </StackPanel>
    </GroupBox>
    <UniformGrid Columns="2">
      $(Get-KindXaml 'N' 'Claude needs me')
      $(Get-KindXaml 'F' 'Claude is finished')
    </UniformGrid>
    <GroupBox Header="Popup look" Margin="4" Padding="8">
      <StackPanel>
        <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition Width="80"/><ColumnDefinition/><ColumnDefinition Width="90"/><ColumnDefinition/></Grid.ColumnDefinitions>
          <Grid.RowDefinitions><RowDefinition/><RowDefinition/><RowDefinition/></Grid.RowDefinitions>
          <Label Content="Style"/><ComboBox x:Name="Pstyle" Grid.Column="1" AutomationProperties.Name="Style"/>
          <Label Content="Animation" Grid.Column="2" Margin="14,0,0,0"/><ComboBox x:Name="Panimation" Grid.Column="3" AutomationProperties.Name="Animation"/>
          <Label Content="Position" Grid.Row="1"/><ComboBox x:Name="Pposition" Grid.Row="1" Grid.Column="1" AutomationProperties.Name="Position"/>
          <Label Content="Size" Grid.Row="1" Grid.Column="2" Margin="14,0,0,0"/><ComboBox x:Name="Psize" Grid.Row="1" Grid.Column="3" AutomationProperties.Name="Size"/>
          <Label Content="Theme" Grid.Row="2"/><ComboBox x:Name="Ptheme" Grid.Row="2" Grid.Column="1" AutomationProperties.Name="Theme"/>
        </Grid>
        <TextBlock x:Name="StyleNote" Text="Windows controls the look of its own notifications, so the other choices here do not apply." Foreground="#5A5D63" TextWrapping="Wrap" Margin="0,4,0,0"/>
      </StackPanel>
    </GroupBox>
    <DockPanel Margin="4,6,4,0">
      <Button x:Name="Reset" Content="Reset to defaults" DockPanel.Dock="Left"/>
      <Button x:Name="Cancel" Content="Cancel" DockPanel.Dock="Right" IsCancel="True" MinWidth="84"/>
      <Button x:Name="Save" Content="Save" DockPanel.Dock="Right" IsDefault="True" MinWidth="84" Margin="0,4,8,4"/>
      <TextBlock x:Name="Message" Margin="12,0" Foreground="#5A5D63" TextWrapping="Wrap"/>
    </DockPanel>
  </StackPanel>
</Window>
"@

$script:Win = [System.Windows.Markup.XamlReader]::Parse($xaml)
$script:Kinds = [ordered]@{ N = 'needsInput'; F = 'finished' }
$script:FormBase = $null    # keeps the settings that have no control here (opacity, animation speed)

function Get-Control([string]$Name) { $script:Win.FindName($Name) }

function Add-Choice($Combo, [string]$Label, $Value) {
    $item = New-Object System.Windows.Controls.ComboBoxItem
    $item.Content = $Label; $item.Tag = $Value
    [void]$Combo.Items.Add($item)
}

function Select-Choice($Combo, $Value) {
    foreach ($item in $Combo.Items) { if ($item.Tag -eq $Value) { $Combo.SelectedItem = $item; return $true } }
    $false
}

function Select-SoundFile($Combo, [string]$Value) {
    # Files in sounds\ are stored by name only, so accept either form.
    if ([IO.Path]::IsPathRooted($Value) -and [IO.Path]::GetDirectoryName($Value) -eq $SoundsDir) { $Value = [IO.Path]::GetFileName($Value) }
    if (Select-Choice $Combo $Value) { return }
    $missing = -not (Test-Path -LiteralPath $(if ([IO.Path]::IsPathRooted($Value)) { $Value } else { Join-Path $SoundsDir $Value }))
    Add-Choice $Combo ([IO.Path]::GetFileName($Value) + $(if ($missing) { ' (missing)' })) $Value
    [void](Select-Choice $Combo $Value)
}

function Set-Form($Config) {
    $script:FormBase = $Config
    (Get-Control 'SoundOn').IsChecked = $Config.soundEnabled
    (Get-Control 'PopupOn').IsChecked = $Config.popupEnabled
    (Get-Control 'FromTerminal').IsChecked = $Config.alertFrom.terminal
    (Get-Control 'FromVscode').IsChecked = $Config.alertFrom.vscode
    (Get-Control 'FromDesktop').IsChecked = $Config.alertFrom.desktop
    foreach ($id in $Kinds.Keys) {
        $k = $Config[$Kinds[$id]]
        (Get-Control "${id}Enabled").IsChecked = $k.enabled
        Select-SoundFile (Get-Control "${id}Sound") $k.sound
        (Get-Control "${id}Volume").Value = $k.volume
        [void](Select-Choice (Get-Control "${id}Repeat") $k.repeat)
        (Get-Control "${id}Swatch").Background = Get-Brush $k.accentColor
        (Get-Control "${id}Swatch").Tag = $k.accentColor
        (Get-Control "${id}Seconds").Value = $k.popupSeconds
    }
    foreach ($name in 'style', 'animation', 'position', 'size', 'theme') { [void](Select-Choice (Get-Control "P$name") $Config.popup[$name]) }
}

function Get-Form {
    $c = New-DefaultConfig
    $c.soundEnabled = [bool](Get-Control 'SoundOn').IsChecked
    $c.popupEnabled = [bool](Get-Control 'PopupOn').IsChecked
    $c.alertFrom.terminal = [bool](Get-Control 'FromTerminal').IsChecked
    $c.alertFrom.vscode = [bool](Get-Control 'FromVscode').IsChecked
    $c.alertFrom.desktop = [bool](Get-Control 'FromDesktop').IsChecked
    foreach ($id in $Kinds.Keys) {
        $k = $c[$Kinds[$id]]
        $k.enabled = [bool](Get-Control "${id}Enabled").IsChecked
        $k.sound = [string](Get-Control "${id}Sound").SelectedItem.Tag
        $k.volume = [int](Get-Control "${id}Volume").Value
        $k.repeat = [int](Get-Control "${id}Repeat").SelectedItem.Tag
        $k.accentColor = [string](Get-Control "${id}Swatch").Tag
        $k.popupSeconds = [int](Get-Control "${id}Seconds").Value
    }
    foreach ($name in 'style', 'animation', 'position', 'size', 'theme') { $c.popup[$name] = [string](Get-Control "P$name").SelectedItem.Tag }
    $c.popup.opacity = $FormBase.popup.opacity
    $c.popup.animationMs = $FormBase.popup.animationMs
    $c
}

function Update-StyleNote {
    $custom = (Get-Control 'Pstyle').SelectedItem.Tag -ne 'windows'
    foreach ($name in 'Panimation', 'Pposition', 'Psize', 'Ptheme') { (Get-Control $name).IsEnabled = $custom }
    (Get-Control 'StyleNote').Visibility = $(if ($custom) { 'Hidden' } else { 'Visible' })
}

function Invoke-UiAction([scriptblock]$Action) {
    # An error in a button must not close the window.
    try { (Get-Control 'Message').Text = ''; & $Action }
    catch { Write-Log 'settings' $_; (Get-Control 'Message').Text = 'That did not work. Details are in notify.log.' }
}

# Fill the lists
foreach ($id in $Kinds.Keys) {
    $combo = Get-Control "${id}Sound"
    foreach ($f in Get-ChildItem -LiteralPath $SoundsDir -File | Where-Object { $_.Extension -in '.wav', '.mp3' }) { Add-Choice $combo "$($f.Name) (yours)" $f.Name }
    foreach ($f in Get-ChildItem -Path "$env:WINDIR\Media\*.wav") { Add-Choice $combo $f.BaseName $f.FullName }
    $combo = Get-Control "${id}Repeat"
    Add-Choice $combo 'Once' 1; Add-Choice $combo 'Twice' 2; Add-Choice $combo 'Three times' 3
}
$labels = @{ custom = 'Animated popup'; windows = 'Windows notification'; auto = 'Same as Windows' }
foreach ($name in 'style', 'animation', 'position', 'size', 'theme') {
    foreach ($v in $Rules[$name]) {
        $text = if ($labels[$v]) { $labels[$v] } else { $v.Substring(0, 1).ToUpper() + $v.Substring(1).Replace('-', ' ') }
        Add-Choice (Get-Control "P$name") $text $v
    }
}

# Buttons. The control's name starts with N or F, which says which alert it belongs to.
foreach ($id in $Kinds.Keys) {
    (Get-Control "${id}Browse").Add_Click({
        $kindId = $this.Name.Substring(0, 1)
        Invoke-UiAction {
            $dlg = New-Object Microsoft.Win32.OpenFileDialog
            $dlg.Title = 'Choose a sound'; $dlg.Filter = 'Sounds (*.wav;*.mp3)|*.wav;*.mp3'
            if ($dlg.ShowDialog($script:Win)) {
                if ($dlg.FileName -match '^[\\/]{2}') { (Get-Control 'Message').Text = 'Choose a sound stored on this computer.' }
                else { Select-SoundFile (Get-Control "${kindId}Sound") $dlg.FileName }
            }
        }
    })
    (Get-Control "${id}Color").Add_Click({
        $kindId = $this.Name.Substring(0, 1)
        Invoke-UiAction {
            $swatch = Get-Control "${kindId}Swatch"
            $dlg = New-Object System.Windows.Forms.ColorDialog
            $dlg.FullOpen = $true
            $dlg.Color = [System.Drawing.ColorTranslator]::FromHtml($swatch.Tag)
            if ($dlg.ShowDialog() -eq 'OK') {
                $hex = '#{0:X2}{1:X2}{2:X2}' -f $dlg.Color.R, $dlg.Color.G, $dlg.Color.B
                $swatch.Tag = $hex; $swatch.Background = Get-Brush $hex
            }
        }
    })
    (Get-Control "${id}Preview").Add_Click({
        $kindId = $this.Name.Substring(0, 1)
        Invoke-UiAction {
            $cfg = Get-Form
            if (-not $cfg.soundEnabled -and -not $cfg.popupEnabled) { (Get-Control 'Message').Text = 'Sound and popup are both off.'; return }
            $kind = $Kinds[$kindId]
            $text = if ($kind -eq 'finished') { 'Waiting for your next message' } else { 'Claude has a question' }
            Start-Alert $kind $cfg (New-Content $kind 'C:\my-project' $text 'vscode' 'a3f9') $cfg.soundEnabled $cfg.popupEnabled
        }
    })
}
(Get-Control 'Pstyle').Add_SelectionChanged({ Update-StyleNote })
(Get-Control 'Reset').Add_Click({ Invoke-UiAction { Set-Form (New-DefaultConfig); (Get-Control 'Message').Text = 'Defaults filled in. Choose Save to keep them.' } })
(Get-Control 'Save').Add_Click({ Invoke-UiAction { Save-Config (Get-Form); $script:Win.Close() } })
(Get-Control 'Cancel').Add_Click({ $script:Win.Close() })

Set-Form (Read-Config)
Update-StyleNote
$Win.Add_ContentRendered({ [void]$this.Activate() })
[void]$Win.ShowDialog()
Wait-Alerts $MaxLifeMs   # let a preview that is still showing finish
