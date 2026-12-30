# The settings window. Loaded by "notify.ps1 -Settings", which provides the config and alert functions.
# Keep this file ASCII: Windows PowerShell 5.1 misreads UTF-8 without a BOM.

Import-Ui

# Colors of the window itself. "Accent" is separate: each alert's section uses that alert's own color.
$script:Palettes = @{
    dark  = @{ Bg = '#131315'; Card = '#1B1B1E'; Edge = '#29292E'; Field = '#26262A'; Hover = '#323238'; Raised = '#3A3A41'; Ink = '#F3F3F5'; Muted = '#9C9CA6'; Main = '#F3F3F5'; OnMain = '#131315' }
    light = @{ Bg = '#F6F6F7'; Card = '#FFFFFF'; Edge = '#E6E6EA'; Field = '#EFEFF2'; Hover = '#E3E3E8'; Raised = '#FFFFFF'; Ink = '#18181B'; Muted = '#65656E'; Main = '#18181B'; OnMain = '#FFFFFF' }
}
$script:Swatches = [ordered]@{ '#E8833A' = 'Orange'; '#3FA66B' = 'Green'; '#4C8DF6' = 'Blue'; '#9B6CF0' = 'Purple'; '#E85D8A' = 'Pink' }

function Get-KindXaml([string]$Id, [string]$Title, [int]$Column) {
@"
<Border x:Name="${Id}Card" Style="{StaticResource Card}" Grid.Column="$Column">
  <StackPanel>
    <DockPanel Margin="0,0,0,10">
      <CheckBox x:Name="${Id}Enabled" DockPanel.Dock="Right" AutomationProperties.Name="$Title alerts"/>
      <Ellipse Width="8" Height="8" Fill="{DynamicResource Accent}" Margin="0,1,10,0"/>
      <TextBlock Text="$Title" FontSize="14" FontWeight="SemiBold"/>
    </DockPanel>
    <Grid x:Name="${Id}Body">
      <Grid.ColumnDefinitions><ColumnDefinition Width="78"/><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
      <Grid.RowDefinitions><RowDefinition Height="42"/><RowDefinition Height="36"/><RowDefinition Height="42"/><RowDefinition Height="36"/><RowDefinition Height="36"/></Grid.RowDefinitions>
      <TextBlock Style="{StaticResource Muted}" Text="Sound"/>
      <ComboBox x:Name="${Id}Sound" Grid.Column="1" AutomationProperties.Name="$Title sound"/>
      <Button x:Name="${Id}Browse" Style="{StaticResource Icon}" Grid.Column="2" Margin="6,0,0,0" Content="&#xE712;" ToolTip="Choose your own file" AutomationProperties.Name="$Title browse"/>
      <TextBlock Style="{StaticResource Muted}" Text="Volume" Grid.Row="1"/>
      <Slider x:Name="${Id}Volume" Grid.Row="1" Grid.Column="1" Maximum="100" SmallChange="1" LargeChange="10" AutomationProperties.Name="$Title volume"/>
      <TextBlock Style="{StaticResource Value}" Grid.Row="1" Grid.Column="2" Text="{Binding Value, ElementName=${Id}Volume, StringFormat={}{0:0}%}"/>
      <TextBlock Style="{StaticResource Muted}" Text="Play" Grid.Row="2"/>
      <ListBox x:Name="${Id}Repeat" Grid.Row="2" Grid.Column="1" Grid.ColumnSpan="2" AutomationProperties.Name="$Title repeat"/>
      <TextBlock Style="{StaticResource Muted}" Text="On screen" Grid.Row="3"/>
      <Slider x:Name="${Id}Seconds" Grid.Row="3" Grid.Column="1" Minimum="2" Maximum="30" SmallChange="1" LargeChange="5" AutomationProperties.Name="$Title seconds on screen"/>
      <TextBlock Style="{StaticResource Value}" Grid.Row="3" Grid.Column="2" Text="{Binding Value, ElementName=${Id}Seconds, StringFormat={}{0:0} s}"/>
      <TextBlock Style="{StaticResource Muted}" Text="Color" Grid.Row="4"/>
      <StackPanel Orientation="Horizontal" Grid.Row="4" Grid.Column="1" Grid.ColumnSpan="2">
        <ListBox x:Name="${Id}Color" Style="{StaticResource Dots}" AutomationProperties.Name="$Title color"/>
        <Button x:Name="${Id}Custom" Style="{StaticResource Icon}" Width="22" Height="22" FontSize="9" Content="&#xE710;" ToolTip="Another color" AutomationProperties.Name="$Title custom color"/>
      </StackPanel>
    </Grid>
    <Button x:Name="${Id}Preview" Margin="0,12,0,0" AutomationProperties.Name="Preview $Title">
      <StackPanel Orientation="Horizontal">
        <TextBlock Text="&#xE768;" FontFamily="Segoe MDL2 Assets" FontSize="10" Foreground="{DynamicResource Accent}" Margin="0,1,8,0"/>
        <TextBlock Text="Preview"/>
      </StackPanel>
    </Button>
  </StackPanel>
</Border>
"@
}

$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Claude Alerts" Width="780" SizeToContent="Height" ResizeMode="CanMinimize" WindowStartupLocation="CenterScreen"
        FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="13" Background="{DynamicResource Bg}" Foreground="{DynamicResource Ink}"
        UseLayoutRounding="True" TextOptions.TextFormattingMode="Display">
  <WindowChrome.WindowChrome>
    <WindowChrome CaptionHeight="56" ResizeBorderThickness="0" GlassFrameThickness="-1" UseAeroCaptionButtons="False"/>
  </WindowChrome.WindowChrome>
  <Window.Resources>
    <SolidColorBrush x:Key="Accent" Color="#E8833A"/>

    <Style x:Key="Focus"><Setter Property="Control.Template"><Setter.Value><ControlTemplate>
      <Rectangle Margin="-3" RadiusX="9" RadiusY="9" Stroke="{DynamicResource Accent}" StrokeThickness="1.5"/>
    </ControlTemplate></Setter.Value></Setter></Style>

    <Style TargetType="TextBlock"><Setter Property="VerticalAlignment" Value="Center"/></Style>
    <Style x:Key="Muted" TargetType="TextBlock"><Setter Property="VerticalAlignment" Value="Center"/><Setter Property="Foreground" Value="{DynamicResource Muted}"/></Style>
    <Style x:Key="Value" TargetType="TextBlock" BasedOn="{StaticResource Muted}"><Setter Property="MinWidth" Value="42"/><Setter Property="TextAlignment" Value="Right"/></Style>
    <Style x:Key="Card" TargetType="Border">
      <Setter Property="Background" Value="{DynamicResource Card}"/><Setter Property="BorderBrush" Value="{DynamicResource Edge}"/>
      <Setter Property="BorderThickness" Value="1"/><Setter Property="CornerRadius" Value="14"/><Setter Property="Padding" Value="18,14,18,16"/>
    </Style>

    <Style TargetType="Button">
      <Setter Property="Background" Value="{DynamicResource Field}"/><Setter Property="Foreground" Value="{DynamicResource Ink}"/>
      <Setter Property="Height" Value="34"/><Setter Property="Padding" Value="18,0"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border x:Name="B" Background="{TemplateBinding Background}" CornerRadius="8" Padding="{TemplateBinding Padding}">
          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="B" Property="Opacity" Value="0.7"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Quiet" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Background" Value="Transparent"/><Setter Property="Foreground" Value="{DynamicResource Muted}"/><Setter Property="Padding" Value="12,0"/>
    </Style>
    <Style x:Key="Icon" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="FontFamily" Value="Segoe MDL2 Assets"/><Setter Property="FontSize" Value="13"/><Setter Property="Width" Value="34"/><Setter Property="Padding" Value="0"/>
    </Style>
    <Style x:Key="Caption" TargetType="Button" BasedOn="{StaticResource Icon}">
      <Setter Property="Background" Value="Transparent"/><Setter Property="Foreground" Value="{DynamicResource Muted}"/><Setter Property="FontSize" Value="10"/><Setter Property="Height" Value="30"/>
      <Setter Property="WindowChrome.IsHitTestVisibleInChrome" Value="True"/>
    </Style>
    <Style x:Key="Main" TargetType="Button">
      <Setter Property="Foreground" Value="{DynamicResource OnMain}"/><Setter Property="Height" Value="34"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border x:Name="B" Background="{DynamicResource Main}" CornerRadius="8" Padding="26,0"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="Opacity" Value="0.88"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="B" Property="Opacity" Value="0.7"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>

    <!-- On/off switch -->
    <Style TargetType="CheckBox">
      <Setter Property="Foreground" Value="{DynamicResource Ink}"/><Setter Property="Cursor" Value="Hand"/><Setter Property="VerticalAlignment" Value="Center"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="CheckBox">
        <StackPanel Orientation="Horizontal" Background="Transparent">
          <Grid Width="36" Height="20">
            <Border Background="{DynamicResource Hover}" CornerRadius="10"/>
            <Border x:Name="On" Background="{DynamicResource Accent}" CornerRadius="10" Opacity="0"/>
            <Ellipse Width="14" Height="14" Fill="White" HorizontalAlignment="Left" Margin="3,0,0,0"><Ellipse.RenderTransform><TranslateTransform x:Name="Knob"/></Ellipse.RenderTransform></Ellipse>
          </Grid>
          <ContentPresenter x:Name="Label" Margin="10,0,0,0" VerticalAlignment="Center"/>
        </StackPanel>
        <ControlTemplate.Triggers>
          <Trigger Property="HasContent" Value="False"><Setter TargetName="Label" Property="Visibility" Value="Collapsed"/></Trigger>
          <Trigger Property="IsChecked" Value="True">
            <Trigger.EnterActions><BeginStoryboard><Storyboard>
              <DoubleAnimation Storyboard.TargetName="Knob" Storyboard.TargetProperty="X" To="16" Duration="0:0:0.14"/><DoubleAnimation Storyboard.TargetName="On" Storyboard.TargetProperty="Opacity" To="1" Duration="0:0:0.14"/>
            </Storyboard></BeginStoryboard></Trigger.EnterActions>
            <Trigger.ExitActions><BeginStoryboard><Storyboard>
              <DoubleAnimation Storyboard.TargetName="Knob" Storyboard.TargetProperty="X" To="0" Duration="0:0:0.14"/><DoubleAnimation Storyboard.TargetName="On" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.14"/>
            </Storyboard></BeginStoryboard></Trigger.ExitActions>
          </Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>

    <!-- Pill that can be on or off -->
    <Style x:Key="Chip" TargetType="CheckBox">
      <Setter Property="Foreground" Value="{DynamicResource Muted}"/><Setter Property="Cursor" Value="Hand"/><Setter Property="Margin" Value="8,0,0,0"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="CheckBox">
        <Border x:Name="B" CornerRadius="15" Height="30" Padding="12,0,14,0" BorderThickness="1" BorderBrush="{DynamicResource Edge}" Background="Transparent">
          <StackPanel Orientation="Horizontal">
            <TextBlock x:Name="Mark" Text="&#xE73E;" FontFamily="Segoe MDL2 Assets" FontSize="10" Foreground="{DynamicResource Accent}" VerticalAlignment="Center" Margin="0,1,7,0" Opacity="0"/>
            <ContentPresenter VerticalAlignment="Center"/>
          </StackPanel>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="Background" Value="{DynamicResource Field}"/></Trigger>
          <Trigger Property="IsChecked" Value="True"><Setter TargetName="B" Property="Background" Value="{DynamicResource Field}"/><Setter TargetName="Mark" Property="Opacity" Value="1"/><Setter Property="Foreground" Value="{DynamicResource Ink}"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>

    <!-- Row of choices, one selected -->
    <Style x:Key="Segment" TargetType="ListBoxItem">
      <Setter Property="Foreground" Value="{DynamicResource Muted}"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem">
        <Border x:Name="B" Background="Transparent" CornerRadius="6" Padding="10,0"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="{DynamicResource Ink}"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter TargetName="B" Property="Background" Value="{DynamicResource Raised}"/><Setter Property="Foreground" Value="{DynamicResource Ink}"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="ListBox">
      <Setter Property="Height" Value="32"/><Setter Property="VerticalAlignment" Value="Center"/><Setter Property="ItemContainerStyle" Value="{StaticResource Segment}"/>
      <Setter Property="ItemsPanel"><Setter.Value><ItemsPanelTemplate><UniformGrid Rows="1"/></ItemsPanelTemplate></Setter.Value></Setter>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBox">
        <Border Background="{DynamicResource Field}" CornerRadius="8" Padding="3"><ItemsPresenter/></Border>
      </ControlTemplate></Setter.Value></Setter>
    </Style>

    <!-- Color dots -->
    <Style x:Key="Dot" TargetType="ListBoxItem">
      <Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem">
        <Grid Width="22" Height="22" Margin="0,0,8,0" Background="Transparent">
          <Ellipse x:Name="Ring" Stroke="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}" StrokeThickness="1.5" Opacity="0"/>
          <Ellipse Margin="4" Fill="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}"/>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Ring" Property="Opacity" Value="0.45"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter TargetName="Ring" Property="Opacity" Value="1"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Dots" TargetType="ListBox">
      <Setter Property="VerticalAlignment" Value="Center"/><Setter Property="ItemContainerStyle" Value="{StaticResource Dot}"/>
      <Setter Property="ItemsPanel"><Setter.Value><ItemsPanelTemplate><StackPanel Orientation="Horizontal"/></ItemsPanelTemplate></Setter.Value></Setter>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBox"><ItemsPresenter/></ControlTemplate></Setter.Value></Setter>
    </Style>

    <!-- Little screen for choosing where the popup goes -->
    <Style x:Key="Spot" TargetType="ListBoxItem">
      <Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem">
        <Grid Background="Transparent"><Border x:Name="B" Width="46" Height="18" CornerRadius="5" Background="{DynamicResource Hover}"/></Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="Background" Value="{DynamicResource Muted}"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter TargetName="B" Property="Background" Value="{DynamicResource Accent}"/></Trigger>
          <Trigger Property="Tag" Value="{x:Null}"><Setter Property="Visibility" Value="Hidden"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Screen" TargetType="ListBox">
      <Setter Property="ItemContainerStyle" Value="{StaticResource Spot}"/>
      <Setter Property="ItemsPanel"><Setter.Value><ItemsPanelTemplate><UniformGrid Rows="2" Columns="3"/></ItemsPanelTemplate></Setter.Value></Setter>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBox">
        <Border Background="{DynamicResource Field}" CornerRadius="10" Padding="4"><ItemsPresenter/></Border>
      </ControlTemplate></Setter.Value></Setter>
    </Style>

    <!-- Slider -->
    <Style x:Key="Bar" TargetType="RepeatButton"><Setter Property="Focusable" Value="False"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RepeatButton">
      <Grid Background="Transparent"><Border Height="4" CornerRadius="2" Background="{TemplateBinding Background}"/></Grid>
    </ControlTemplate></Setter.Value></Setter></Style>
    <Style TargetType="Slider">
      <Setter Property="VerticalAlignment" Value="Center"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="IsSnapToTickEnabled" Value="True"/><Setter Property="TickFrequency" Value="1"/><Setter Property="IsMoveToPointEnabled" Value="True"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Slider">
        <Track x:Name="PART_Track" Height="20">
          <Track.DecreaseRepeatButton><RepeatButton Style="{StaticResource Bar}" Command="Slider.DecreaseLarge" Background="{DynamicResource Accent}"/></Track.DecreaseRepeatButton>
          <Track.IncreaseRepeatButton><RepeatButton Style="{StaticResource Bar}" Command="Slider.IncreaseLarge" Background="{DynamicResource Hover}"/></Track.IncreaseRepeatButton>
          <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb">
            <Ellipse Width="14" Height="14" Fill="White" Stroke="{DynamicResource Accent}" StrokeThickness="3"/>
          </ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
        </Track>
      </ControlTemplate></Setter.Value></Setter>
    </Style>

    <!-- Thin scroll bar -->
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="8"/><Setter Property="MinWidth" Value="8"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar">
        <Track x:Name="PART_Track" IsDirectionReversed="True">
          <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border Background="{DynamicResource Muted}" Opacity="0.5" CornerRadius="2" Margin="2,2"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
        </Track>
      </ControlTemplate></Setter.Value></Setter>
    </Style>

    <!-- Drop-down -->
    <Style TargetType="ComboBoxItem">
      <Setter Property="Foreground" Value="{DynamicResource Ink}"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ComboBoxItem">
        <Border x:Name="B" Background="Transparent" CornerRadius="6" Padding="10,6"><ContentPresenter/></Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsSelected" Value="True"><Setter Property="FontWeight" Value="SemiBold"/></Trigger>
          <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="B" Property="Background" Value="{DynamicResource Field}"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="ComboBox">
      <Setter Property="Foreground" Value="{DynamicResource Ink}"/><Setter Property="Height" Value="34"/><Setter Property="Cursor" Value="Hand"/><Setter Property="MaxDropDownHeight" Value="280"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ComboBox">
        <Grid>
          <ToggleButton Focusable="False" ClickMode="Press" IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
            <ToggleButton.Template><ControlTemplate TargetType="ToggleButton">
              <Border x:Name="B" Background="{DynamicResource Field}" CornerRadius="8"/>
              <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="Background" Value="{DynamicResource Hover}"/></Trigger></ControlTemplate.Triggers>
            </ControlTemplate></ToggleButton.Template>
          </ToggleButton>
          <DockPanel IsHitTestVisible="False" Margin="12,0,10,0">
            <TextBlock DockPanel.Dock="Right" Text="&#xE70D;" FontFamily="Segoe MDL2 Assets" FontSize="9" Foreground="{DynamicResource Muted}" VerticalAlignment="Center" Margin="8,1,0,0"/>
            <TextBlock Text="{Binding SelectionBoxItem, RelativeSource={RelativeSource TemplatedParent}}" TextTrimming="CharacterEllipsis" VerticalAlignment="Center"/>
          </DockPanel>
          <Popup x:Name="PART_Popup" IsOpen="{TemplateBinding IsDropDownOpen}" AllowsTransparency="True" Focusable="False" PopupAnimation="Fade" VerticalOffset="4">
            <Border Background="{DynamicResource Card}" BorderBrush="{DynamicResource Edge}" BorderThickness="1" CornerRadius="10" Padding="4" MinWidth="{TemplateBinding ActualWidth}" MaxHeight="{TemplateBinding MaxDropDownHeight}">
              <ScrollViewer VerticalScrollBarVisibility="Auto"><ItemsPresenter KeyboardNavigation.DirectionalNavigation="Contained"/></ScrollViewer>
            </Border>
          </Popup>
        </Grid>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
  </Window.Resources>

  <DockPanel>
    <DockPanel DockPanel.Dock="Top" Height="56" Margin="24,0,12,0" LastChildFill="False">
      <TextBlock Text="Claude Alerts" FontSize="16" FontWeight="SemiBold"/>
      <Button x:Name="CloseWindow" Style="{StaticResource Caption}" DockPanel.Dock="Right" Content="&#xE8BB;" AutomationProperties.Name="Close"/>
      <Button x:Name="Minimize" Style="{StaticResource Caption}" DockPanel.Dock="Right" Content="&#xE921;" AutomationProperties.Name="Minimize"/>
      <ListBox x:Name="WindowTheme" DockPanel.Dock="Right" Width="180" Height="30" Margin="0,0,12,0" WindowChrome.IsHitTestVisibleInChrome="True" AutomationProperties.Name="Window theme"/>
    </DockPanel>

    <DockPanel DockPanel.Dock="Bottom" Margin="24,14,24,20">
      <Button x:Name="Reset" Style="{StaticResource Quiet}" Content="Reset to defaults" Margin="-12,0,0,0"/>
      <Button x:Name="Save" Style="{StaticResource Main}" Content="Save" DockPanel.Dock="Right" IsDefault="True"/>
      <Button x:Name="Cancel" Style="{StaticResource Quiet}" Content="Cancel" DockPanel.Dock="Right" IsCancel="True" Margin="0,0,8,0"/>
      <TextBlock x:Name="Message" Style="{StaticResource Muted}" Margin="12,0" TextTrimming="CharacterEllipsis"/>
    </DockPanel>

    <ScrollViewer VerticalScrollBarVisibility="Auto" Focusable="False">
      <StackPanel Margin="24,0,24,0">
        <Border Style="{StaticResource Card}" Padding="18,12">
          <DockPanel LastChildFill="False">
            <CheckBox x:Name="SoundOn" Content="Sound" Margin="0,0,26,0"/>
            <CheckBox x:Name="PopupOn" Content="Popup"/>
            <StackPanel Orientation="Horizontal" DockPanel.Dock="Right">
              <TextBlock Style="{StaticResource Muted}" Text="Alert me from" Margin="0,0,6,0"/>
              <CheckBox x:Name="FromTerminal" Style="{StaticResource Chip}" Content="Terminal"/>
              <CheckBox x:Name="FromVscode" Style="{StaticResource Chip}" Content="VS Code"/>
              <CheckBox x:Name="FromDesktop" Style="{StaticResource Chip}" Content="Desktop app"/>
            </StackPanel>
          </DockPanel>
        </Border>

        <Grid Margin="0,12">
          <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="12"/><ColumnDefinition/></Grid.ColumnDefinitions>
          $(Get-KindXaml 'N' 'Needs you' 0)
          $(Get-KindXaml 'F' 'Finished' 2)
        </Grid>

        <Border Style="{StaticResource Card}">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition Width="92"/><ColumnDefinition/><ColumnDefinition Width="28"/><ColumnDefinition Width="204"/></Grid.ColumnDefinitions>
            <Grid.RowDefinitions><RowDefinition Height="38"/><RowDefinition Height="38"/><RowDefinition Height="38"/><RowDefinition Height="38"/></Grid.RowDefinitions>
            <TextBlock Style="{StaticResource Muted}" Text="Popup"/><ListBox x:Name="Pstyle" Grid.Column="1" AutomationProperties.Name="Popup style"/>
            <TextBlock Style="{StaticResource Muted}" Text="Animation" Grid.Row="1"/><ListBox x:Name="Panimation" Grid.Row="1" Grid.Column="1" AutomationProperties.Name="Animation"/>
            <TextBlock Style="{StaticResource Muted}" Text="Size" Grid.Row="2"/><ListBox x:Name="Psize" Grid.Row="2" Grid.Column="1" AutomationProperties.Name="Size"/>
            <TextBlock Style="{StaticResource Muted}" Text="Popup theme" Grid.Row="3"/><ListBox x:Name="Ptheme" Grid.Row="3" Grid.Column="1" AutomationProperties.Name="Popup theme"/>
            <DockPanel Grid.Column="3" Grid.RowSpan="4" Margin="0,3">
              <TextBlock x:Name="PositionLabel" Style="{StaticResource Muted}" DockPanel.Dock="Bottom" HorizontalAlignment="Center" Margin="0,8,0,0"/>
              <ListBox x:Name="Pposition" Style="{StaticResource Screen}" AutomationProperties.Name="Position"/>
            </DockPanel>
          </Grid>
        </Border>
      </StackPanel>
    </ScrollViewer>
  </DockPanel>
</Window>
"@

$script:Win = [System.Windows.Markup.XamlReader]::Parse($xaml)
$script:Kinds = [ordered]@{ N = 'needsInput'; F = 'finished' }
$script:FormBase = $null    # keeps the settings that have no control here (opacity, animation speed)

function Get-Control([string]$Name) { $script:Win.FindName($Name) }

function Add-Choice($Combo, [string]$Label, $Value) {
    $item = if ($Combo -is [System.Windows.Controls.ComboBox]) { New-Object System.Windows.Controls.ComboBoxItem } else { New-Object System.Windows.Controls.ListBoxItem }
    $item.Content = $Label; $item.Tag = $Value
    [System.Windows.Automation.AutomationProperties]::SetName($item, $Label)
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

function Select-Color([string]$Id, [string]$Hex) {
    $dots = Get-Control "${Id}Color"
    if (-not (Select-Choice $dots $Hex)) { Add-Choice $dots "Custom $Hex" $Hex; [void](Select-Choice $dots $Hex) }
}

# Repaints the window. "auto" follows Windows.
function Set-WindowTheme([string]$Theme) {
    if ($Theme -eq 'auto') {
        $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
        $Theme = if ((Get-ItemProperty $key -ErrorAction SilentlyContinue).AppsUseLightTheme -eq 0) { 'dark' } else { 'light' }
    }
    foreach ($name in $Palettes[$Theme].Keys) { $script:Win.Resources[$name] = Get-Brush $Palettes[$Theme][$name] }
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
        Select-Color $id $k.accentColor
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
        $k.accentColor = [string](Get-Control "${id}Color").SelectedItem.Tag
        $k.popupSeconds = [int](Get-Control "${id}Seconds").Value
    }
    foreach ($name in 'style', 'animation', 'position', 'size', 'theme') { $c.popup[$name] = [string](Get-Control "P$name").SelectedItem.Tag }
    $c.settingsTheme = [string](Get-Control 'WindowTheme').SelectedItem.Tag
    $c.popup.opacity = $FormBase.popup.opacity
    $c.popup.animationMs = $FormBase.popup.animationMs
    $c
}

# Dims whatever has no effect with the current choices.
function Update-Dimming {
    $on = @{}
    foreach ($id in $Kinds.Keys) { $on["${id}Body"] = [bool](Get-Control "${id}Enabled").IsChecked }
    # Windows controls the look of its own notifications.
    foreach ($name in 'Panimation', 'Pposition', 'Psize', 'Ptheme') { $on[$name] = (Get-Control 'Pstyle').SelectedItem.Tag -ne 'windows' }
    foreach ($name in $on.Keys) { $c = Get-Control $name; $c.IsEnabled = $on[$name]; $c.Opacity = $(if ($on[$name]) { 1 } else { 0.35 }) }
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
    Add-Choice $combo 'Once' 1; Add-Choice $combo 'Twice' 2; Add-Choice $combo '3 times' 3
    foreach ($hex in $Swatches.Keys) { Add-Choice (Get-Control "${id}Color") $Swatches[$hex] $hex }
}
$labels = @{ custom = 'Animated'; windows = 'Windows notification' }
$lists = [ordered]@{
    Pstyle = $Rules.style; Panimation = $Rules.animation; Psize = $Rules.size; Ptheme = $Rules.theme; WindowTheme = $Rules.settingsTheme
    Pposition = 'top-left', 'top-center', 'top-right', 'bottom-left', $null, 'bottom-right'   # as laid out on the little screen
}
foreach ($name in $lists.Keys) {
    foreach ($v in $lists[$name]) {
        if (-not $v) {
            $gap = New-Object System.Windows.Controls.ListBoxItem
            $gap.IsEnabled = $false; [void](Get-Control $name).Items.Add($gap); continue
        }
        $text = if ($labels[$v]) { $labels[$v] } else { $v.Substring(0, 1).ToUpper() + $v.Substring(1).Replace('-', ' ') }
        Add-Choice (Get-Control $name) $text $v
    }
    # Ctrl+click would otherwise leave nothing selected.
    (Get-Control $name).Add_SelectionChanged({ if ($null -eq $this.SelectedItem -and $_.RemovedItems.Count) { $this.SelectedItem = $_.RemovedItems[0] } })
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
    foreach ($list in 'Repeat', 'Color') {
        (Get-Control "$id$list").Add_SelectionChanged({ if ($null -eq $this.SelectedItem -and $_.RemovedItems.Count) { $this.SelectedItem = $_.RemovedItems[0] } })
    }
    # Everything in this alert's section takes on the alert's color.
    (Get-Control "${id}Color").Add_SelectionChanged({
        if ($this.SelectedItem) { (Get-Control "$($this.Name.Substring(0, 1))Card").Resources['Accent'] = Get-Brush $this.SelectedItem.Tag }
    })
    (Get-Control "${id}Enabled").Add_Click({ Update-Dimming })
    (Get-Control "${id}Custom").Add_Click({
        $kindId = $this.Name.Substring(0, 1)
        Invoke-UiAction {
            $dlg = New-Object System.Windows.Forms.ColorDialog
            $dlg.FullOpen = $true
            $dlg.Color = [System.Drawing.ColorTranslator]::FromHtml((Get-Control "${kindId}Color").SelectedItem.Tag)
            if ($dlg.ShowDialog() -eq 'OK') {
                Select-Color $kindId ('#{0:X2}{1:X2}{2:X2}' -f $dlg.Color.R, $dlg.Color.G, $dlg.Color.B)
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
(Get-Control 'Pstyle').Add_SelectionChanged({ if ($this.SelectedItem) { Update-Dimming } })
(Get-Control 'Pposition').Add_SelectionChanged({ if ($this.SelectedItem) { (Get-Control 'PositionLabel').Text = $this.SelectedItem.Content } })
(Get-Control 'Minimize').Add_Click({ $script:Win.WindowState = 'Minimized' })
(Get-Control 'CloseWindow').Add_Click({ $script:Win.Close() })
(Get-Control 'Reset').Add_Click({ Invoke-UiAction { Set-Form (New-DefaultConfig); Update-Dimming; (Get-Control 'Message').Text = 'Defaults filled in. Choose Save to keep them.' } })
(Get-Control 'Save').Add_Click({ Invoke-UiAction { Save-Config (Get-Form); $script:Win.Close() } })
(Get-Control 'Cancel').Add_Click({ $script:Win.Close() })

$start = Read-Config
Set-Form $start
Update-Dimming
[void](Select-Choice (Get-Control 'WindowTheme') $start.settingsTheme)
Set-WindowTheme $start.settingsTheme
# The window's own theme is kept at once, without waiting for Save. Nothing else is written.
(Get-Control 'WindowTheme').Add_SelectionChanged({
    if (-not $this.SelectedItem) { return }
    Invoke-UiAction {
        Set-WindowTheme $this.SelectedItem.Tag
        $saved = Read-Config
        $saved.settingsTheme = [string]$this.SelectedItem.Tag
        Save-Config $saved
    }
})
$Win.MaxHeight = [System.Windows.SystemParameters]::WorkArea.Height
$Win.Add_ContentRendered({ [void]$this.Activate() })
[void]$Win.ShowDialog()
Wait-Alerts $MaxLifeMs   # let a preview that is still showing finish
