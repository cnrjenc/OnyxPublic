@echo off
rem ============================================================
rem  Onyx Launcher - single file. Double-click to start.
rem  Debug: Onyx.bat debug     All data lives in this folder.
rem ============================================================
setlocal
set "ONYX_ROOT=%~dp0"
set "ONYX_SELF=%~f0"
set "PSEXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "BOOT=$t=[IO.File]::ReadAllText($env:ONYX_SELF,[Text.Encoding]::UTF8); $m='#ONYX-PS-BEGIN'; $i=$t.LastIndexOf($m); if($i -lt 0){ exit 1 }; Invoke-Expression $t.Substring($i+$m.Length)"
if /i "%~1"=="debug" goto debug
start "" "%PSEXE%" -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -Command "%BOOT%"
exit /b
:debug
"%PSEXE%" -NoProfile -STA -ExecutionPolicy Bypass -NoExit -Command "%BOOT%"
exit /b
#ONYX-PS-BEGIN

$ErrorActionPreference = 'Stop'
$global:Root = if ($env:ONYX_ROOT) { $env:ONYX_ROOT.TrimEnd('\') } else { (Get-Location).Path }
foreach ($d in @('logs','run','game','cache')) {
    $p = Join-Path $global:Root $d
    if (-not (Test-Path -LiteralPath $p)) { New-Item -ItemType Directory -Path $p -Force | Out-Null }
}
function Write-Log { param([string]$Msg,[string]$Level='INFO')
    try { Add-Content -LiteralPath (Join-Path $global:Root 'logs\launcher.log') -Value ('{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$Level,$Msg) -Encoding UTF8 } catch { }
}

try {
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Net.Http
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
[System.Net.ServicePointManager]::DefaultConnectionLimit = 64
$global:Http = New-Object System.Net.Http.HttpClient
$global:Http.Timeout = [TimeSpan]::FromSeconds(90)
$global:Http.DefaultRequestHeaders.UserAgent.ParseAdd('OnyxLauncher/1.0')
$global:ManifestUrl = 'https://piston-meta.mojang.com/mc/game/version_manifest_v2.json'
$global:JavaMetaUrl = 'https://launchermeta.mojang.com/v1/products/java-runtime/2ec0cc96c44e5a76b9c8b7c39df7210883d12871/all.json'
$global:ResBase = 'https://resources.download.minecraft.net/'
$global:Mirror = Join-Path $env:APPDATA '.minecraft'
$global:JavaCache = @{}

$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Onyx" Width="832" Height="557"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ResizeMode="NoResize" WindowStartupLocation="CenterScreen" ShowInTaskbar="True"
        FontFamily="Segoe UI" UseLayoutRounding="True"
        TextOptions.TextFormattingMode="Display" TextOptions.TextRenderingMode="ClearType">
  <Window.Resources>
    <SolidColorBrush x:Key="Ink" Color="#ECECEC"/>
    <SolidColorBrush x:Key="Mid" Color="#9A9A9E"/>
    <SolidColorBrush x:Key="Dim" Color="#7A7A7E"/>
    <SolidColorBrush x:Key="Surf" Color="#141416"/>
    <SolidColorBrush x:Key="Accent" Color="#10C07F"/>
    <SolidColorBrush x:Key="AccentHi" Color="#19D693"/>
    <SolidColorBrush x:Key="AccentLo" Color="#0CA46C"/>

    <Style x:Key="Dot" TargetType="Button">
      <Setter Property="Width" Value="13"/><Setter Property="Height" Value="13"/>
      <Setter Property="Margin" Value="0,0,5,0"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Grid Background="Transparent">
              <Ellipse x:Name="E" Width="9" Height="9" Fill="#4A4A4E" RenderTransformOrigin="0.5,0.5">
                <Ellipse.RenderTransform><ScaleTransform x:Name="DS" ScaleX="1" ScaleY="1"/></Ellipse.RenderTransform>
              </Ellipse>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="E" Property="Fill" Value="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}"/>
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="DS" Storyboard.TargetProperty="ScaleX" To="1.22" Duration="0:0:0.15"/>
                  <DoubleAnimation Storyboard.TargetName="DS" Storyboard.TargetProperty="ScaleY" To="1.22" Duration="0:0:0.15"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="DS" Storyboard.TargetProperty="ScaleX" To="1" Duration="0:0:0.2"/>
                  <DoubleAnimation Storyboard.TargetName="DS" Storyboard.TargetProperty="ScaleY" To="1" Duration="0:0:0.2"/>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="NavIcon" TargetType="Button">
      <Setter Property="Width" Value="46"/><Setter Property="Height" Value="46"/>
      <Setter Property="Foreground" Value="{StaticResource Mid}"/>
      <Setter Property="FontFamily" Value="Segoe MDL2 Assets"/><Setter Property="FontSize" Value="16"/>
      <Setter Property="Cursor" Value="Hand"/><Setter Property="Opacity" Value="0"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Grid>
              <Border x:Name="Hov" Background="#1B1B20" CornerRadius="8" Opacity="0"/>
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter Property="Foreground" Value="{StaticResource Ink}"/>
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Hov" Storyboard.TargetProperty="Opacity" To="1" Duration="0:0:0.16"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Hov" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.24"/>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Card" TargetType="Button">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Grid>
              <Border x:Name="Bd" Background="#141416" BorderBrush="#26262B" BorderThickness="1" CornerRadius="8"/>
              <Border x:Name="Hov" Background="#1D1D22" CornerRadius="8" Opacity="0"/>
              <Border x:Name="Ring" BorderBrush="#10C07F" BorderThickness="1" CornerRadius="8" Opacity="0"/>
              <ContentPresenter/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="BorderBrush" Value="#3A3A42"/>
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Hov" Storyboard.TargetProperty="Opacity" To="1" Duration="0:0:0.16"/>
                  <DoubleAnimation Storyboard.TargetName="Ring" Storyboard.TargetProperty="Opacity" To="0.35" Duration="0:0:0.2"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Hov" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.24"/>
                  <DoubleAnimation Storyboard.TargetName="Ring" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.24"/>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Play" TargetType="Button">
      <Setter Property="Foreground" Value="#FFFFFF"/>
      <Setter Property="FontSize" Value="14"/><Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Grid RenderTransformOrigin="0.5,0.5">
              <Grid.RenderTransform>
                <TransformGroup><ScaleTransform x:Name="Sc" ScaleX="1" ScaleY="1"/><TranslateTransform x:Name="Pt" Y="0"/></TransformGroup>
              </Grid.RenderTransform>
              <Border x:Name="Bd" Background="#10C07F" CornerRadius="8"/>
              <Border x:Name="Hov" Background="#19D693" CornerRadius="8" Opacity="0"/>
              <Border x:Name="Dis" Background="#1F1F23" CornerRadius="8" Opacity="0"/>
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Hov" Storyboard.TargetProperty="Opacity" To="1" Duration="0:0:0.16"/>
                  <DoubleAnimation Storyboard.TargetName="Sc" Storyboard.TargetProperty="ScaleX" To="1.022" Duration="0:0:0.18"/>
                  <DoubleAnimation Storyboard.TargetName="Sc" Storyboard.TargetProperty="ScaleY" To="1.022" Duration="0:0:0.18"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Hov" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.24"/>
                  <DoubleAnimation Storyboard.TargetName="Sc" Storyboard.TargetProperty="ScaleX" To="1" Duration="0:0:0.22"/>
                  <DoubleAnimation Storyboard.TargetName="Sc" Storyboard.TargetProperty="ScaleY" To="1" Duration="0:0:0.22"/>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Pt" Storyboard.TargetProperty="Y" To="1.5" Duration="0:0:0.08"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Pt" Storyboard.TargetProperty="Y" To="0" Duration="0:0:0.22"/>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter Property="Foreground" Value="#8E8E93"/>
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Dis" Storyboard.TargetProperty="Opacity" To="1" Duration="0:0:0.2"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Dis" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.25"/>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Input" TargetType="TextBox">
      <Setter Property="Foreground" Value="{StaticResource Ink}"/>
      <Setter Property="CaretBrush" Value="{StaticResource Accent}"/>
      <Setter Property="SelectionBrush" Value="{StaticResource Accent}"/>
      <Setter Property="BorderThickness" Value="1"/><Setter Property="Height" Value="32"/>
      <Setter Property="FontSize" Value="12"/><Setter Property="Padding" Value="10,0"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TextBox">
            <Grid>
              <Border Background="#141416" BorderBrush="#26262B" BorderThickness="1" CornerRadius="6"/>
              <Border x:Name="Foc" BorderBrush="#10C07F" BorderThickness="1" CornerRadius="6" Opacity="0"/>
              <ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}" VerticalAlignment="Center"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsKeyboardFocused" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Foc" Storyboard.TargetProperty="Opacity" To="1" Duration="0:0:0.18"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Foc" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.25"/>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Ghost" TargetType="Button">
      <Setter Property="Foreground" Value="{StaticResource Mid}"/>
      <Setter Property="FontSize" Value="11"/><Setter Property="Height" Value="30"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Grid>
              <Border Background="#131315" BorderBrush="#2A2A30" BorderThickness="1" CornerRadius="6"/>
              <Border x:Name="Hov" Background="#202026" CornerRadius="6" Opacity="0"/>
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" Margin="12,0"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter Property="Foreground" Value="{StaticResource Ink}"/>
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Hov" Storyboard.TargetProperty="Opacity" To="1" Duration="0:0:0.15"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Hov" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.22"/>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Mini" TargetType="Button" BasedOn="{StaticResource Ghost}">
      <Setter Property="Height" Value="26"/><Setter Property="FontSize" Value="10"/>
    </Style>

    <Style x:Key="ComboItem" TargetType="ComboBoxItem">
      <Setter Property="Foreground" Value="{StaticResource Ink}"/><Setter Property="FontSize" Value="12"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBoxItem">
            <Grid>
              <Border x:Name="Hov" Background="#212127" CornerRadius="5" Opacity="0"/>
              <ContentPresenter Margin="11,7"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsHighlighted" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Hov" Storyboard.TargetProperty="Opacity" To="1" Duration="0:0:0.12"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Hov" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.18"/>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Combo" TargetType="ComboBox">
      <Setter Property="Foreground" Value="{StaticResource Ink}"/>
      <Setter Property="Height" Value="32"/><Setter Property="FontSize" Value="12"/>
      <Setter Property="ItemContainerStyle" Value="{StaticResource ComboItem}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBox">
            <Grid>
              <ToggleButton Focusable="False" ClickMode="Press"
                            IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
                <ToggleButton.Template>
                  <ControlTemplate TargetType="ToggleButton">
                    <Grid>
                      <Border Background="#141416" BorderBrush="#26262B" BorderThickness="1" CornerRadius="6"/>
                      <Border x:Name="Hov" Background="#1D1D22" CornerRadius="6" Opacity="0"/>
                      <Path HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,11,0"
                            Data="M 0 0 L 4 4 L 8 0" Stroke="#7A7A7E" StrokeThickness="1.3"/>
                    </Grid>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True">
                        <Trigger.EnterActions><BeginStoryboard><Storyboard>
                          <DoubleAnimation Storyboard.TargetName="Hov" Storyboard.TargetProperty="Opacity" To="1" Duration="0:0:0.15"/>
                        </Storyboard></BeginStoryboard></Trigger.EnterActions>
                        <Trigger.ExitActions><BeginStoryboard><Storyboard>
                          <DoubleAnimation Storyboard.TargetName="Hov" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.2"/>
                        </Storyboard></BeginStoryboard></Trigger.ExitActions>
                      </Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </ToggleButton.Template>
              </ToggleButton>
              <ContentPresenter Margin="11,0,26,0" VerticalAlignment="Center" IsHitTestVisible="False"
                                Content="{TemplateBinding SelectionBoxItem}" ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"/>
              <Popup Placement="Bottom" Focusable="False" AllowsTransparency="True" PopupAnimation="Fade"
                     IsOpen="{TemplateBinding IsDropDownOpen}">
                <Border Background="#141416" BorderBrush="#2A2A30" BorderThickness="1" CornerRadius="8" Margin="0,5,0,0" MaxHeight="210" Padding="4"
                        MinWidth="{Binding ActualWidth, RelativeSource={RelativeSource TemplatedParent}}">
                  <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><ItemsPresenter/></ScrollViewer>
                </Border>
              </Popup>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Switch" TargetType="ToggleButton">
      <Setter Property="Width" Value="40"/><Setter Property="Height" Value="22"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ToggleButton">
            <Grid>
              <Border x:Name="Track" CornerRadius="11" Background="#232327" BorderBrush="#2E2E33" BorderThickness="1"/>
              <Border x:Name="On" CornerRadius="11" Background="#0E3D2C" BorderBrush="#10C07F" BorderThickness="1" Opacity="0"/>
              <Ellipse x:Name="Knob" Width="16" Height="16" Fill="#7A7A7E" HorizontalAlignment="Left" Margin="3,0,0,0">
                <Ellipse.RenderTransform><TranslateTransform x:Name="Kx" X="0"/></Ellipse.RenderTransform>
              </Ellipse>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Knob" Property="Fill" Value="{StaticResource Accent}"/>
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="On" Storyboard.TargetProperty="Opacity" To="1" Duration="0:0:0.2"/>
                  <DoubleAnimation Storyboard.TargetName="Kx" Storyboard.TargetProperty="X" To="18" Duration="0:0:0.24">
                    <DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction>
                  </DoubleAnimation>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="On" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.2"/>
                  <DoubleAnimation Storyboard.TargetName="Kx" Storyboard.TargetProperty="X" To="0" Duration="0:0:0.24">
                    <DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction>
                  </DoubleAnimation>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Thumb" TargetType="Thumb">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Thumb">
            <Border x:Name="T" CornerRadius="3" Background="#2E2E34" Margin="2,0"/>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="T" Property="Background" Value="#43434C"/></Trigger>
              <Trigger Property="IsDragging" Value="True"><Setter TargetName="T" Property="Background" Value="#10C07F"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="{x:Type ScrollBar}">
      <Setter Property="Width" Value="8"/><Setter Property="Background" Value="Transparent"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Grid Background="Transparent">
              <Track x:Name="PART_Track" IsDirectionReversed="True">
                <Track.DecreaseRepeatButton>
                  <RepeatButton Command="ScrollBar.PageUpCommand" Focusable="False" IsTabStop="False">
                    <RepeatButton.Template><ControlTemplate TargetType="RepeatButton"><Border Background="Transparent"/></ControlTemplate></RepeatButton.Template>
                  </RepeatButton>
                </Track.DecreaseRepeatButton>
                <Track.IncreaseRepeatButton>
                  <RepeatButton Command="ScrollBar.PageDownCommand" Focusable="False" IsTabStop="False">
                    <RepeatButton.Template><ControlTemplate TargetType="RepeatButton"><Border Background="Transparent"/></ControlTemplate></RepeatButton.Template>
                  </RepeatButton>
                </Track.IncreaseRepeatButton>
                <Track.Thumb><Thumb Style="{StaticResource Thumb}"/></Track.Thumb>
              </Track>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="VerItem" TargetType="ListBoxItem">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ListBoxItem">
            <Grid>
              <Border x:Name="Sel" Background="#123528" CornerRadius="6" Opacity="0"/>
              <Border x:Name="Hov" Background="#1E1E23" CornerRadius="6" Opacity="0"/>
              <ContentPresenter Margin="11,7"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Hov" Storyboard.TargetProperty="Opacity" To="1" Duration="0:0:0.13"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Hov" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.2"/>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
              <Trigger Property="IsSelected" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Sel" Storyboard.TargetProperty="Opacity" To="1" Duration="0:0:0.2"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimation Storyboard.TargetName="Sel" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.2"/>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <DataTemplate x:Key="VerTpl">
      <Grid>
        <StackPanel HorizontalAlignment="Left">
          <TextBlock Text="{Binding Title}" FontSize="12" Foreground="#ECECEC"/>
          <TextBlock Text="{Binding Sub}" FontSize="9.5" Foreground="#7A7A7E" Margin="0,1,0,0"/>
        </StackPanel>
        <TextBlock Text="{Binding Badge}" FontSize="8.5" Foreground="{Binding BadgeBrush}" HorizontalAlignment="Right" VerticalAlignment="Center"/>
      </Grid>
    </DataTemplate>
  </Window.Resources>

  <Grid Margin="16">
    <Border x:Name="Card" CornerRadius="10" Background="#0B0B0C" BorderBrush="#242426" BorderThickness="1">
      <Border.Effect><DropShadowEffect Color="#000000" BlurRadius="28" ShadowDepth="0" Opacity="0.62"/></Border.Effect>
      <Border.RenderTransform><TranslateTransform x:Name="RootShift" Y="0"/></Border.RenderTransform>
      <Grid x:Name="CardInner">
        <Grid.RowDefinitions><RowDefinition Height="30"/><RowDefinition Height="50"/><RowDefinition Height="*"/></Grid.RowDefinitions>

        <Border Grid.Row="0" x:Name="TitleBar" Background="#141416" BorderBrush="#1F1F22" BorderThickness="0,0,0,1">
          <StackPanel Orientation="Horizontal" Margin="14,0,0,0" VerticalAlignment="Center">
            <Button x:Name="DotClose" Style="{StaticResource Dot}"><Button.Tag><SolidColorBrush Color="#E5484D"/></Button.Tag></Button>
            <Button x:Name="DotMin" Style="{StaticResource Dot}"><Button.Tag><SolidColorBrush Color="#E2A03F"/></Button.Tag></Button>
            <Button x:Name="DotTop" Style="{StaticResource Dot}"><Button.Tag><SolidColorBrush Color="#10C07F"/></Button.Tag></Button>
          </StackPanel>
        </Border>

        <Border Grid.Row="1" Background="#0D0D0F" BorderBrush="#1C1C1F" BorderThickness="0,0,0,1">
          <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Center">
            <Grid Width="46" Height="46">
              <Button x:Name="NavAccount" Style="{StaticResource NavIcon}" Content="&#xE77B;"/>
              <Ellipse x:Name="IndAccount" Width="5" Height="5" Fill="#10C07F" Opacity="0"
                       HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,9,8,0" IsHitTestVisible="False"/>
            </Grid>
            <Grid Width="46" Height="46">
              <Button x:Name="NavPlay" Style="{StaticResource NavIcon}" Content="&#xE768;"/>
              <Ellipse x:Name="IndPlay" Width="5" Height="5" Fill="#10C07F" Opacity="0"
                       HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,9,8,0" IsHitTestVisible="False"/>
            </Grid>
            <Grid Width="46" Height="46">
              <Button x:Name="NavSettings" Style="{StaticResource NavIcon}" Content="&#xE713;"/>
              <Ellipse x:Name="IndSettings" Width="5" Height="5" Fill="#10C07F" Opacity="0"
                       HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,9,8,0" IsHitTestVisible="False"/>
            </Grid>
          </StackPanel>
        </Border>

        <Grid Grid.Row="2">
          <Grid.Background>
            <RadialGradientBrush GradientOrigin="0.5,0.3" Center="0.5,0.3" RadiusX="0.85" RadiusY="1">
              <GradientStop Color="#121215" Offset="0"/><GradientStop Color="#09090A" Offset="1"/>
            </RadialGradientBrush>
          </Grid.Background>
          <Ellipse Width="560" Height="440" HorizontalAlignment="Left" VerticalAlignment="Top" Margin="-180,-190,0,0" IsHitTestVisible="False">
            <Ellipse.Fill><RadialGradientBrush><GradientStop Color="#1C10C07F" Offset="0"/><GradientStop Color="#0010C07F" Offset="1"/></RadialGradientBrush></Ellipse.Fill>
            <Ellipse.RenderTransform><TranslateTransform x:Name="Amb1"/></Ellipse.RenderTransform>
          </Ellipse>
          <Ellipse Width="620" Height="480" HorizontalAlignment="Right" VerticalAlignment="Bottom" Margin="0,0,-220,-220" IsHitTestVisible="False">
            <Ellipse.Fill><RadialGradientBrush><GradientStop Color="#162A7F8C" Offset="0"/><GradientStop Color="#002A7F8C" Offset="1"/></RadialGradientBrush></Ellipse.Fill>
            <Ellipse.RenderTransform><TranslateTransform x:Name="Amb2"/></Ellipse.RenderTransform>
          </Ellipse>
          <Border x:Name="HoverGlow" IsHitTestVisible="False" Opacity="0" HorizontalAlignment="Stretch" VerticalAlignment="Stretch">
            <Border.Background>
              <RadialGradientBrush x:Name="HoverBrush" GradientOrigin="0.5,0.5" Center="0.5,0.5" RadiusX="0.28" RadiusY="0.42" MappingMode="RelativeToBoundingBox">
                <GradientStop Color="#3A10C07F" Offset="0"/>
                <GradientStop Color="#1810C07F" Offset="0.45"/>
                <GradientStop Color="#0010C07F" Offset="1"/>
              </RadialGradientBrush>
            </Border.Background>
          </Border>
          <Rectangle IsHitTestVisible="False" Opacity="0.45">
            <Rectangle.Fill>
              <DrawingBrush TileMode="Tile" Viewport="0,0,4,4" ViewportUnits="Absolute" Stretch="None">
                <DrawingBrush.Drawing><GeometryDrawing Brush="#0FFFFFFF"><GeometryDrawing.Geometry><RectangleGeometry Rect="0,0,1,1"/></GeometryDrawing.Geometry></GeometryDrawing></DrawingBrush.Drawing>
              </DrawingBrush>
            </Rectangle.Fill>
          </Rectangle>

           <Grid x:Name="PagePlay">
             <Grid.RenderTransform><TranslateTransform x:Name="PlayShift" Y="0"/></Grid.RenderTransform>
            <StackPanel x:Name="PlayCluster" HorizontalAlignment="Center" VerticalAlignment="Bottom" Width="240" Margin="0,0,0,22" Opacity="0">
              <StackPanel.RenderTransform><TranslateTransform x:Name="ClusterShift" Y="0"/></StackPanel.RenderTransform>
              <Button x:Name="VersionCard" Style="{StaticResource Card}" Height="54">
                <Grid Margin="14,0">
                  <StackPanel VerticalAlignment="Center" HorizontalAlignment="Left">
                    <TextBlock x:Name="VerTitle" Text="Loading" FontSize="13" FontWeight="SemiBold" Foreground="#ECECEC"/>
                    <TextBlock x:Name="VerSub" Text="Fetching version list" FontSize="9.5" Foreground="#7A7A7E" Margin="0,2,0,0"/>
                  </StackPanel>
                  <Path HorizontalAlignment="Right" VerticalAlignment="Center" Data="M 0 0 L 4 4 L 8 0" Stroke="#7A7A7E" StrokeThickness="1.3"/>
                </Grid>
              </Button>
              <Popup x:Name="VersionPopup" PlacementTarget="{Binding ElementName=VersionCard}" Placement="Top" VerticalOffset="-8"
                     StaysOpen="False" AllowsTransparency="True" PopupAnimation="None">
                <Border x:Name="PopCard" Background="#141416" BorderBrush="#2A2A30" BorderThickness="1" CornerRadius="8" Width="240" Padding="5" Opacity="0">
                  <Border.RenderTransform><TranslateTransform x:Name="PopShift" Y="0"/></Border.RenderTransform>
                  <ListBox x:Name="VersionList" Background="Transparent" BorderThickness="0" MaxHeight="240"
                           ItemTemplate="{StaticResource VerTpl}" ItemContainerStyle="{StaticResource VerItem}"
                           ScrollViewer.HorizontalScrollBarVisibility="Disabled" ScrollViewer.VerticalScrollBarVisibility="Auto"/>
                </Border>
              </Popup>
              <Grid Margin="0,18,0,0" Height="44">
                <Border x:Name="PlayGlow" CornerRadius="10" Background="#10C07F" Opacity="0.2" IsHitTestVisible="False">
                  <Border.Effect><BlurEffect Radius="26"/></Border.Effect>
                </Border>
                <Button x:Name="PlayBtn" Style="{StaticResource Play}" Content="PLAY"/>
              </Grid>
              <Grid Margin="0,13,0,0" Height="16">
                <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <Border x:Name="ProgTrack" Grid.Column="0" Height="3" VerticalAlignment="Center" CornerRadius="1.5" Background="#1B1B20" Opacity="0">
                  <Border x:Name="ProgFill" HorizontalAlignment="Left" Width="0" CornerRadius="1.5" Background="#10C07F"/>
                </Border>
                <Button x:Name="CancelBtn" Grid.Column="1" Style="{StaticResource Mini}" Content="&#xE711;" FontFamily="Segoe MDL2 Assets"
                        Width="20" Height="18" Margin="8,0,0,0" Opacity="0" IsEnabled="False"/>
              </Grid>
              <TextBlock x:Name="StatusLine" Text="Ready to play" FontSize="9.5" Foreground="#7A7A7E"
                         TextAlignment="Center" TextWrapping="Wrap" Margin="0,6,0,0"/>
            </StackPanel>
          </Grid>

          <Grid x:Name="PageAccount" Visibility="Collapsed" Margin="26,20,26,18" Opacity="0">
            <Grid.RenderTransform><TranslateTransform x:Name="AccShift" Y="0"/></Grid.RenderTransform>
            <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
            <StackPanel Grid.Row="0" Margin="0,0,0,14">
              <TextBlock x:Name="AccTitle" Text="Offline accounts" FontSize="15" FontWeight="SemiBold" Foreground="#ECECEC"/>
              <TextBlock x:Name="AccSub" Text="Local profiles for singleplayer and LAN" FontSize="10" Foreground="#7A7A7E" Margin="0,3,0,0"/>
            </StackPanel>
            <Border Grid.Row="1" Background="#101012" BorderBrush="#1F1F23" BorderThickness="1" CornerRadius="8">
              <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Padding="9">
                <StackPanel x:Name="AccList"/>
              </ScrollViewer>
            </Border>
            <Grid Grid.Row="2" Margin="0,12,0,0">
              <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
              <TextBox x:Name="NewNick" Style="{StaticResource Input}" Grid.Column="0" MaxLength="16"/>
              <Button x:Name="AddAcc" Style="{StaticResource Ghost}" Grid.Column="1" Content="Add account" Height="32" Margin="8,0,0,0"/>
            </Grid>
          </Grid>

          <Grid x:Name="PageSettings" Visibility="Collapsed" Margin="26,20,26,18" Opacity="0">
            <Grid.RenderTransform><TranslateTransform x:Name="SetShift" Y="0"/></Grid.RenderTransform>
            <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
              <StackPanel Width="430" HorizontalAlignment="Left">
                <TextBlock x:Name="SetTitle" Text="Settings" FontSize="15" FontWeight="SemiBold" Foreground="#ECECEC" Margin="0,0,0,16"/>
                <TextBlock x:Name="MemLabel" Text="MEMORY" FontSize="9" Foreground="#7A7A7E" Margin="2,0,0,6"/>
                <ComboBox x:Name="RamBox" Style="{StaticResource Combo}" Width="150" HorizontalAlignment="Left"/>
                <TextBlock x:Name="JavaLabel" Text="JAVA" FontSize="9" Foreground="#7A7A7E" Margin="2,16,0,6"/>
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <TextBox x:Name="JavaBox" Style="{StaticResource Input}" Grid.Column="0"/>
                  <Button x:Name="JavaBrowse" Style="{StaticResource Ghost}" Grid.Column="1" Content="Browse" Height="32" Margin="8,0,0,0"/>
                </Grid>
                <TextBlock x:Name="ResLabel" Text="GAME WINDOW" FontSize="9" Foreground="#7A7A7E" Margin="2,16,0,6"/>
                <StackPanel Orientation="Horizontal">
                  <TextBox x:Name="WBox" Style="{StaticResource Input}" Width="80"/>
                  <TextBlock Text="&#xD7;" Foreground="#7A7A7E" VerticalAlignment="Center" Margin="10,0"/>
                  <TextBox x:Name="HBox" Style="{StaticResource Input}" Width="80"/>
                </StackPanel>
                <TextBlock x:Name="DlLabel" Text="DOWNLOAD THREADS" FontSize="9" Foreground="#7A7A7E" Margin="2,16,0,6"/>
                <ComboBox x:Name="ThreadBox" Style="{StaticResource Combo}" Width="150" HorizontalAlignment="Left"/>
                <Grid Margin="0,18,0,0">
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <TextBlock x:Name="CloseLabel" Text="Close launcher after the game starts" FontSize="11.5" Foreground="#ECECEC" VerticalAlignment="Center"/>
                  <ToggleButton x:Name="CloseSwitch" Style="{StaticResource Switch}" Grid.Column="1" IsChecked="True"/>
                </Grid>
                <Grid Margin="0,14,0,0">
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <TextBlock x:Name="SnapLabel" Text="Show snapshots in the version list" FontSize="11.5" Foreground="#ECECEC" VerticalAlignment="Center"/>
                  <ToggleButton x:Name="SnapSwitch" Style="{StaticResource Switch}" Grid.Column="1"/>
                </Grid>
                <Grid Margin="0,14,0,0">
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <TextBlock x:Name="VerifyLabel" Text="Verify downloaded files (SHA1)" FontSize="11.5" Foreground="#ECECEC" VerticalAlignment="Center"/>
                  <ToggleButton x:Name="VerifySwitch" Style="{StaticResource Switch}" Grid.Column="1" IsChecked="True"/>
                </Grid>
                <Grid Margin="0,16,0,0">
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <TextBlock x:Name="LangLabel" Text="Language" FontSize="11.5" Foreground="#ECECEC" VerticalAlignment="Center"/>
                  <StackPanel Orientation="Horizontal" Grid.Column="1">
                    <Button x:Name="LangEn" Style="{StaticResource Mini}" Content="EN" Width="42"/>
                    <Button x:Name="LangRu" Style="{StaticResource Mini}" Content="RU" Width="42" Margin="6,0,0,0"/>
                  </StackPanel>
                </Grid>
                <TextBlock x:Name="DirLabel" Text="GAME FOLDER" FontSize="9" Foreground="#7A7A7E" Margin="2,18,0,6"/>
                <TextBox x:Name="DirBox" Style="{StaticResource Input}" IsReadOnly="True" Foreground="#7A7A7E"/>
                <StackPanel Orientation="Horizontal" Margin="0,16,0,0">
                  <Button x:Name="OpenLogs" Style="{StaticResource Ghost}" Content="Open logs"/>
                  <Button x:Name="OpenGame" Style="{StaticResource Ghost}" Content="Open game folder" Margin="8,0,0,0"/>
                </StackPanel>
                <TextBlock x:Name="SetNote" Text="" FontSize="9.5" Foreground="#5A5A5E" Margin="2,14,0,0" TextWrapping="Wrap"/>
              </StackPanel>
            </ScrollViewer>
          </Grid>
        </Grid>
      </Grid>
    </Border>
  </Grid>
</Window>
'@

[xml]$xml = $xaml
$reader = New-Object System.Xml.XmlNodeReader $xml
$global:W = [Windows.Markup.XamlReader]::Load($reader)
$reader.Close()
$global:Ready = $false

function El { param([string]$n) $global:W.FindName($n) }
function Brush { param([string]$hex) (New-Object System.Windows.Media.BrushConverter).ConvertFromString($hex) }
function Anim { param($Target,$Prop,[double]$To,[int]$Ms=180,[double]$From=[double]::NaN,[int]$Delay=0,[switch]$Ease)
    if ($null -eq $Target) { return }
    try {
        if ($Target -is [System.Windows.Media.Animation.Animatable] -and $Target.IsFrozen) { return }
        $a = New-Object System.Windows.Media.Animation.DoubleAnimation
        if (-not [double]::IsNaN($From)) { $a.From = $From }
        $a.To = $To
        $a.Duration = New-Object System.Windows.Duration ([TimeSpan]::FromMilliseconds($Ms))
        if ($Delay -gt 0) { $a.BeginTime = [TimeSpan]::FromMilliseconds($Delay) }
        if ($Ease) { $e = New-Object System.Windows.Media.Animation.CubicEase; $e.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut; $a.EasingFunction = $e }
        $Target.BeginAnimation($Prop, $a)
    } catch { Write-Log ('anim: ' + $_.Exception.Message) 'WARN' }
}
$global:OP = [System.Windows.UIElement]::OpacityProperty
$global:WID = [System.Windows.FrameworkElement]::WidthProperty
$global:TY = [System.Windows.Media.TranslateTransform]::YProperty
$global:TX = [System.Windows.Media.TranslateTransform]::XProperty
function Set-Clip { param($E,[double]$R)
    try {
        $w = $E.ActualWidth; $h = $E.ActualHeight
        if ($w -le 0 -or $h -le 0) { return }
        $rect = New-Object System.Windows.Rect
        $rect.X = 0; $rect.Y = 0; $rect.Width = $w; $rect.Height = $h
        $geo = New-Object System.Windows.Media.RectangleGeometry
        $geo.Rect = $rect; $geo.RadiusX = $R; $geo.RadiusY = $R
        $E.Clip = $geo
    } catch { Write-Log ('clip: ' + $_.Exception.Message) 'WARN' }
}
function Save-Cfg { try { $global:Cfg | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $global:Root 'config.json') -Encoding UTF8 } catch { Write-Log ('cfg: ' + $_.Exception.Message) 'WARN' } }
function Smooth-Scroll {
    param($sv, [double]$delta)
    if ($null -eq $sv) { return }
    if ($sv.ScrollableHeight -le 0) { return }
    $key = $sv.GetHashCode()
    $cur = $sv.VerticalOffset
    if ($global:ScrollAnim.ContainsKey($key)) { $cur = [double]$global:ScrollAnim[$key] }
    $target = [Math]::Max(0, [Math]::Min($sv.ScrollableHeight, $cur + $delta))
    $global:ScrollAnim[$key] = $target
    $anim = New-Object System.Windows.Media.Animation.DoubleAnimation
    $anim.From = $sv.VerticalOffset
    $anim.To = $target
    $anim.Duration = New-Object System.Windows.Duration ([TimeSpan]::FromMilliseconds(260))
    $ease = New-Object System.Windows.Media.Animation.CubicEase
    $ease.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
    $anim.EasingFunction = $ease
    $anim.FillBehavior = [System.Windows.Media.Animation.FillBehavior]::Stop
    $capturedSV = $sv; $capturedKey = $key; $capturedTarget = $target
    $done = {
        try {
            $capturedSV.ScrollToVerticalOffset($capturedTarget)
            if ($global:ScrollAnim.ContainsKey($capturedKey)) { $global:ScrollAnim.Remove($capturedKey) }
        } catch { }
    }.GetNewClosure()
    $anim.Add_Completed($done)
    $sv.BeginAnimation([System.Windows.Controls.ScrollViewer]::VerticalOffsetProperty, $anim)
}

$global:GameDir = Join-Path $global:Root 'game'
$def = [ordered]@{
    accounts=@(); active=''; version=''; ramGb=4; javaPath=''; width=854; height=480
    closeAfterLaunch=$true; language='en'; lastPlayed=''; showSnapshots=$false; threads=10; verify=$true
    gameDir=$global:GameDir
}
$cfgPath = Join-Path $global:Root 'config.json'
if (Test-Path -LiteralPath $cfgPath) {
    try {
        $j = Get-Content -LiteralPath $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($k in @($def.Keys)) { if (($j.PSObject.Properties.Name -contains $k) -and ($null -ne $j.$k)) { $def[$k] = $j.$k } }
        if ((-not $j.accounts) -and $j.nickname) { $def.accounts = @([pscustomobject]@{ name=[string]$j.nickname }); $def.active = [string]$j.nickname }
    } catch { Write-Log ('cfg read: ' + $_.Exception.Message) 'WARN' }
}
$global:Cfg = [pscustomobject]$def
if (@($global:Cfg.accounts).Count -eq 0) { $global:Cfg.accounts = @([pscustomobject]@{ name='Player' }) }
if (-not $global:Cfg.active) { $global:Cfg.active = [string]@($global:Cfg.accounts)[0].name }

$global:Str = @{
 en = @{
  play='PLAY'; downloading='DOWNLOADING'; launching='LAUNCHING'; ready='Ready to play'; last='Last played'; never='Never played'; just='just now'
  min='{0} min ago'; hour='1 hour ago'; hours='{0} hours ago'; day='1 day ago'; days='{0} days ago'
  release='Release'; latest='Latest Release'; snapshot='Snapshot'; modded='Modded'; installed='INSTALLED'; remote='DOWNLOAD'
  loading='Loading versions'; loadingSub='Fetching manifest from Mojang'; offline='Offline - local versions only'
  accTitle='Offline accounts'; accSub='Local profiles for singleplayer and LAN'; add='Add account'; use='Use'; activeTag='Active'; del='Delete'
  setTitle='Settings'; mem='MEMORY'; java='JAVA'; res='GAME WINDOW'; browse='Browse'; dl='DOWNLOAD THREADS'
  closeAfter='Close launcher after the game starts'; snap='Show snapshots in the version list'; verify='Verify downloaded files (SHA1)'
  lang='Language'; dir='GAME FOLDER'; logs='Open logs'; game='Open game folder'; note='Everything is stored inside {0} only.'
  badNick='Nickname: 3-16 letters, digits or _'; exists='This account already exists'
  phMeta='Fetching version info'; phFiles='Downloading game files'; phAssets='Downloading assets'; phJava='Downloading Java'; phLaunch='Launching Minecraft'
  cancelled='Download cancelled'; dlFailed='Download failed: {0}'; noNet='No connection to Mojang servers'; running='Game running (PID {0})'
  closed='Game closed instantly (code {0}).'; assetsWarn='{0} assets failed - sound may be missing'; gb='{0} GB'
  tipClose='Close'; tipMin='Minimize'; tipTop='Always on top'; confirmDel='Delete account "{0}"?'; confirmTitle='Onyx'
 }
 ru = @{
  play='ИГРАТЬ'; downloading='ЗАГРУЗКА'; launching='ЗАПУСК'; ready='Готов к запуску'; last='Последний запуск'; never='Ещё не запускался'; just='только что'
  min='{0} мин назад'; hour='1 час назад'; hours='{0} ч назад'; day='1 день назад'; days='{0} дн назад'
  release='Релиз'; latest='Последний релиз'; snapshot='Снапшот'; modded='С модами'; installed='УСТАНОВЛЕНО'; remote='СКАЧАТЬ'
  loading='Загрузка версий'; loadingSub='Получаю список с серверов Mojang'; offline='Нет сети - только локальные версии'
  accTitle='Оффлайн-аккаунты'; accSub='Локальные профили для одиночной игры и LAN'; add='Добавить'; use='Выбрать'; activeTag='Активен'; del='Удалить'
  setTitle='Настройки'; mem='ПАМЯТЬ'; java='JAVA'; res='ОКНО ИГРЫ'; browse='Обзор'; dl='ПОТОКОВ ЗАГРУЗКИ'
  closeAfter='Закрывать лаунчер после запуска игры'; snap='Показывать снапшоты в списке версий'; verify='Проверять скачанные файлы (SHA1)'
  lang='Язык'; dir='ПАПКА ИГРЫ'; logs='Открыть логи'; game='Открыть папку игры'; note='Все файлы хранятся только внутри {0}.'
  badNick='Ник: 3-16 латинских букв, цифр или _'; exists='Такой аккаунт уже есть'
  phMeta='Получаю данные версии'; phFiles='Скачиваю файлы игры'; phAssets='Скачиваю ассеты'; phJava='Скачиваю Java'; phLaunch='Запускаю Minecraft'
  cancelled='Загрузка отменена'; dlFailed='Загрузка не удалась: {0}'; noNet='Нет связи с серверами Mojang'; running='Игра запущена (PID {0})'
  closed='Игра закрылась сразу (код {0}).'; assetsWarn='{0} ассетов не скачались - возможен отсутствующий звук'; gb='{0} ГБ'
  tipClose='Закрыть'; tipMin='Свернуть'; tipTop='Поверх всех окон'; confirmDel='Удалить аккаунт "{0}"?'; confirmTitle='Onyx'
 }
}
function T { param([string]$k)
    $l = [string]$global:Cfg.language
    if (-not $global:Str.ContainsKey($l)) { $l = 'en' }
    $v = $global:Str[$l][$k]
    if ($null -eq $v) { $v = $global:Str['en'][$k] }
    return [string]$v
}
function Fmt-Size { param([double]$B)
    if ($B -ge 1GB) { return ('{0:N2} GB' -f ($B/1GB)) }
    if ($B -ge 1MB) { return ('{0:N1} MB' -f ($B/1MB)) }
    return ('{0:N0} KB' -f ($B/1KB))
}
function Format-Ago {
    $iso = [string]$global:Cfg.lastPlayed
    if (-not $iso) { return (T 'never') }
    try { $dt = [datetime]::Parse($iso) } catch { return (T 'never') }
    $sp = (Get-Date) - $dt
    if ($sp.TotalMinutes -lt 1) { return (T 'just') }
    if ($sp.TotalHours -lt 1) { return ((T 'min') -f [int]$sp.TotalMinutes) }
    if ($sp.TotalHours -lt 2) { return (T 'hour') }
    if ($sp.TotalDays -lt 1) { return ((T 'hours') -f [int]$sp.TotalHours) }
    if ($sp.TotalDays -lt 2) { return (T 'day') }
    return ((T 'days') -f [int]$sp.TotalDays)
}
function Set-Status { param([string]$Text,[string]$Kind='dim')
    $hex = '#7A7A7E'
    if ($Kind -eq 'ok') { $hex = '#10C07F' } elseif ($Kind -eq 'err') { $hex = '#E5484D' } elseif ($Kind -eq 'warn') { $hex = '#E2A03F' }
    $s = El 'StatusLine'; $s.Text = $Text; $s.Foreground = Brush $hex
    Anim $s $global:OP 1 170 0.35
    if ((El 'PageAccount').Visibility -eq 'Visible') { $a = El 'AccSub'; $a.Text = $Text; $a.Foreground = Brush $hex; Anim $a $global:OP 1 170 0.35 }
}
function Update-Status { Set-Status ((T 'ready') + '  •  ' + (T 'last') + ' ' + (Format-Ago)) 'dim' }

function Get-LocalVersions {
    $out = @()
    foreach ($r in @((Join-Path $global:GameDir 'versions'), (Join-Path $global:Mirror 'versions'))) {
        if (-not (Test-Path -LiteralPath $r)) { continue }
        foreach ($d in @(Get-ChildItem -LiteralPath $r -Directory -ErrorAction SilentlyContinue)) {
            $jp = Join-Path $d.FullName ($d.Name + '.json')
            if (-not (Test-Path -LiteralPath $jp)) { continue }
            try {
                $j = Get-Content -LiteralPath $jp -Raw -Encoding UTF8 | ConvertFrom-Json
                $kind = 'release'
                if ($j.inheritsFrom) { $kind = 'modded' } elseif ($j.type) { $kind = [string]$j.type }
                if (@($out | Where-Object { $_.Id -eq $d.Name }).Count -eq 0) {
                    $out += [pscustomobject]@{ Id=$d.Name; Kind=$kind; Installed=$true; Url=$null }
                }
            } catch { }
        }
    }
    return $out
}
function Build-Catalog {
    param($Manifest)
    $list = @()
    $latest = ''
    if ($Manifest) { $latest = [string]$Manifest.latest.release }
    $local = @(Get-LocalVersions)
    if ($Manifest) {
        $n = 0
        foreach ($v in $Manifest.versions) {
            $t = [string]$v.type
            if ($t -ne 'release' -and (-not [bool]$global:Cfg.showSnapshots -or $t -ne 'snapshot')) { continue }
            if (@($local | Where-Object { $_.Id -eq $v.id }).Count -gt 0) { continue }
            $list += [pscustomobject]@{ Id=[string]$v.id; Kind=$(if ($t -eq 'snapshot') { 'snapshot' } else { 'release' }); Installed=$false; Url=[string]$v.url }
            $n++
            if ($n -ge 70) { break }
        }
    }
    $list = @($local) + @($list)
    $global:Latest = $latest
    $global:Catalog = $list
    Fill-VersionList
}
function Kind-Text { param($v)
    if ($v.Kind -eq 'snapshot') { return (T 'snapshot') }
    if ($v.Kind -eq 'modded') { return (T 'modded') }
    if ($global:Latest -and $v.Id -eq $global:Latest) { return (T 'latest') }
    return (T 'release')
}
function Fill-VersionList {
    $lb = El 'VersionList'
    $lb.Items.Clear()
    foreach ($v in $global:Catalog) {
        $badge = $(if ($v.Installed) { T 'installed' } else { T 'remote' })
        $col = $(if ($v.Installed) { '#10C07F' } else { '#6A6A6E' })
        $lb.Items.Add([pscustomobject]@{ Title=[string]$v.Id; Sub=((Kind-Text $v) + '  •  ' + [string]$v.Id); Id=[string]$v.Id; Badge=$badge; BadgeBrush=(Brush $col) }) | Out-Null
    }
    $pick = [string]$global:Cfg.version
    $idx = -1
    for ($i=0; $i -lt $lb.Items.Count; $i++) { if ([string]$lb.Items[$i].Id -eq $pick) { $idx = $i; break } }
    if ($idx -lt 0 -and $global:Latest) { for ($i=0; $i -lt $lb.Items.Count; $i++) { if ([string]$lb.Items[$i].Id -eq $global:Latest) { $idx = $i; break } } }
    if ($idx -lt 0 -and $lb.Items.Count -gt 0) { $idx = 0 }
    if ($idx -ge 0) { $lb.SelectedIndex = $idx; $global:Cfg.version = [string]$lb.Items[$idx].Id }
    Update-Card
}
function Update-Card {
    $vt = El 'VerTitle'; $vs = El 'VerSub'; $btn = El 'PlayBtn'
    if (@($global:Catalog).Count -eq 0) { $vt.Text = T 'loading'; $vs.Text = T 'loadingSub'; $btn.IsEnabled = $false; return }
    $id = [string]$global:Cfg.version
    $sel = @($global:Catalog | Where-Object { $_.Id -eq $id })
    if ($sel.Count -eq 0) { $sel = @($global:Catalog[0]); $global:Cfg.version = [string]$sel[0].Id }
    $v = $sel[0]
    $vt.Text = [string]$v.Id
    $vs.Text = (Kind-Text $v) + '  •  ' + [string]$v.Id
    if (-not $global:DL.Running) { $btn.IsEnabled = $true }
    Update-Status
}

$global:CatTimer = New-Object System.Windows.Threading.DispatcherTimer
$global:CatTimer.Interval = [TimeSpan]::FromMilliseconds(90)
$global:CatTimer.Add_Tick({
    $t = $global:CatTask
    if ($null -eq $t) { $global:CatTimer.Stop(); return }
    if (-not $t.IsCompleted) { return }
    $global:CatTimer.Stop()
    $man = $null
    if (-not $t.IsFaulted -and -not $t.IsCanceled) {
        try {
            $bytes = $t.Result
            [System.IO.File]::WriteAllBytes($global:ManifestPath, $bytes)
            $man = ([System.Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json)
        } catch { $man = $null }
    }
    if ($null -eq $man -and (Test-Path -LiteralPath $global:ManifestPath)) {
        try { $man = Get-Content -LiteralPath $global:ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
    }
    Build-Catalog $man
    if ($null -eq $man) { Set-Status (T 'offline') 'warn' }
})
function Load-Catalog {
    $global:ManifestPath = Join-Path $global:Root 'cache\version_manifest.json'
    $fresh = $false
    if (Test-Path -LiteralPath $global:ManifestPath) {
        if (((Get-Date) - (Get-Item -LiteralPath $global:ManifestPath).LastWriteTime).TotalHours -lt 12) { $fresh = $true }
    }
    if ($fresh) {
        try { Build-Catalog (Get-Content -LiteralPath $global:ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json); return } catch { }
    }
    try {
        $global:CatTask = $global:Http.GetByteArrayAsync($global:ManifestUrl)
        $global:CatTimer.Start()
    } catch { Build-Catalog $null }
}

function New-Profile { param([string]$Nick)
    $md5 = [System.Security.Cryptography.MD5]::Create()
    try { $h = $md5.ComputeHash([System.Text.Encoding]::UTF8.GetBytes('OfflinePlayer:' + $Nick)) } finally { $md5.Dispose() }
    $h[6] = ($h[6] -band 0x0F) -bor 0x30
    $h[8] = ($h[8] -band 0x3F) -bor 0x80
    $hex = ($h | ForEach-Object { $_.ToString('x2') }) -join ''
    $uuid = '{0}-{1}-{2}-{3}-{4}' -f $hex.Substring(0,8),$hex.Substring(8,4),$hex.Substring(12,4),$hex.Substring(16,4),$hex.Substring(20,12)
    return [pscustomobject]@{ name=$Nick; uuid=$uuid; token='0'; xuid='0'; clientId='0'; userType='legacy' }
}
function New-Avatar { param([string]$Seed)
    $size = 8
    $md5 = [System.Security.Cryptography.MD5]::Create()
    try { $h = $md5.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Seed)) } finally { $md5.Dispose() }
    $bytes = New-Object byte[] ($size*$size*4)
    $r0 = 14 + ($h[0] % 34); $g0 = 150 + ($h[1] % 90); $b0 = 95 + ($h[2] % 70)
    for ($y=0; $y -lt $size; $y++) {
        for ($x=0; $x -lt 4; $x++) {
            $v = $h[(($y*4+$x) % $h.Length)]
            $on = (($v -band 1) -eq 1)
            $sh = 0.55 + (($v % 60)/100.0)
            for ($k=0; $k -lt 2; $k++) {
                $xx = if ($k -eq 0) { $x } else { $size-1-$x }
                $i = ($y*$size+$xx)*4
                if ($on) {
                    $bytes[$i] = [byte][Math]::Min(255,[int]($b0*$sh))
                    $bytes[$i+1] = [byte][Math]::Min(255,[int]($g0*$sh))
                    $bytes[$i+2] = [byte][Math]::Min(255,[int]($r0*$sh))
                } else { $bytes[$i]=26; $bytes[$i+1]=24; $bytes[$i+2]=22 }
                $bytes[$i+3]=255
            }
        }
    }
    $bmp = [System.Windows.Media.Imaging.BitmapSource]::Create($size,$size,96,96,[System.Windows.Media.PixelFormats]::Bgra32,$null,$bytes,$size*4)
    $bmp.Freeze(); return $bmp
}
function Refresh-Accounts {
    $panel = El 'AccList'; $panel.Children.Clear()
    $sub = El 'AccSub'; $sub.Text = T 'accSub'; $sub.Foreground = Brush '#7A7A7E'
    $i = 0
    foreach ($a in @($global:Cfg.accounts)) {
        $name = [string]$a.name
        $isAct = ($name -eq [string]$global:Cfg.active)
        $row = New-Object System.Windows.Controls.Border
        $row.CornerRadius = New-Object System.Windows.CornerRadius(8)
        $row.Padding = New-Object System.Windows.Thickness(11,9,11,9)
        $row.Margin = New-Object System.Windows.Thickness(0,0,0,7)
        $row.BorderThickness = New-Object System.Windows.Thickness(1)
        $row.Background = Brush $(if ($isAct) { '#11241C' } else { '#141416' })
        $row.BorderBrush = Brush $(if ($isAct) { '#1D4A38' } else { '#212126' })
        $row.Opacity = 0
        $row.RenderTransform = New-Object System.Windows.Media.TranslateTransform
        $g = New-Object System.Windows.Controls.Grid
        $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = New-Object System.Windows.GridLength(44)
        $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = New-Object System.Windows.GridLength(1,[System.Windows.GridUnitType]::Star)
        $c2 = New-Object System.Windows.Controls.ColumnDefinition; $c2.Width = [System.Windows.GridLength]::Auto
        $g.ColumnDefinitions.Add($c0); $g.ColumnDefinitions.Add($c1); $g.ColumnDefinitions.Add($c2)
        $img = New-Object System.Windows.Controls.Image
        $img.Source = New-Avatar (New-Profile $name).uuid
        $img.Width = 32; $img.Height = 32; $img.VerticalAlignment = 'Center'; $img.HorizontalAlignment = 'Left'
        [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($img,[System.Windows.Media.BitmapScalingMode]::NearestNeighbor)
        [System.Windows.Controls.Grid]::SetColumn($img,0); [void]$g.Children.Add($img)
        $mid = New-Object System.Windows.Controls.StackPanel
        $mid.VerticalAlignment = 'Center'; $mid.Margin = New-Object System.Windows.Thickness(4,0,0,0)
        $tb = New-Object System.Windows.Controls.TextBlock; $tb.Text = $name; $tb.FontSize = 13; $tb.Foreground = Brush '#ECECEC'
        [void]$mid.Children.Add($tb)
        $tb2 = New-Object System.Windows.Controls.TextBlock
        $tb2.Text = $(if ($isAct) { T 'activeTag' } else { 'offline' })
        $tb2.FontSize = 9.5; $tb2.Margin = New-Object System.Windows.Thickness(0,2,0,0)
        $tb2.Foreground = Brush $(if ($isAct) { '#10C07F' } else { '#6A6A6E' })
        [void]$mid.Children.Add($tb2)
        [System.Windows.Controls.Grid]::SetColumn($mid,1); [void]$g.Children.Add($mid)
        $acts = New-Object System.Windows.Controls.StackPanel
        $acts.Orientation = 'Horizontal'; $acts.VerticalAlignment = 'Center'
        if (-not $isAct) {
            $use = New-Object System.Windows.Controls.Button
            $use.Style = $global:W.FindResource('Mini'); $use.Content = T 'use'; $use.Tag = $name
            $use.Add_Click({ param($s,$e) $global:Cfg.active = [string]$s.Tag; Save-Cfg; Refresh-Accounts; Update-Status })
            [void]$acts.Children.Add($use)
        }
        $del = New-Object System.Windows.Controls.Button
        $del.Style = $global:W.FindResource('Mini'); $del.Content = T 'del'; $del.Tag = $name
        $del.Margin = New-Object System.Windows.Thickness(6,0,0,0)
        $del.Add_Click({ param($s,$e)
            $n = [string]$s.Tag
            if ("$([System.Windows.MessageBox]::Show(((T 'confirmDel') -f $n),(T 'confirmTitle'),'YesNo','Question'))" -ne 'Yes') { return }
            $global:Cfg.accounts = @(@($global:Cfg.accounts) | Where-Object { [string]$_.name -ne $n })
            if (@($global:Cfg.accounts).Count -eq 0) { $global:Cfg.accounts = @([pscustomobject]@{ name='Player' }) }
            if ([string]$global:Cfg.active -eq $n) { $global:Cfg.active = [string]@($global:Cfg.accounts)[0].name }
            Save-Cfg; Refresh-Accounts; Update-Status
        })
        [void]$acts.Children.Add($del)
        [System.Windows.Controls.Grid]::SetColumn($acts,2); [void]$g.Children.Add($acts)
        $row.Child = $g
        [void]$panel.Children.Add($row)
        $d = [Math]::Min($i,8) * 45
        Anim $row $global:OP 1 260 0 $d -Ease
        Anim $row.RenderTransform $global:TY 0 320 8 $d -Ease
        $i++
    }
}
function Add-Account {
    $tb = El 'NewNick'; $n = $tb.Text.Trim()
    if ($n -notmatch '^[A-Za-z0-9_]{3,16}$') { Set-Status (T 'badNick') 'warn'; return }
    if (@(@($global:Cfg.accounts) | Where-Object { [string]$_.name -eq $n }).Count -gt 0) { Set-Status (T 'exists') 'warn'; return }
    $global:Cfg.accounts = @(@($global:Cfg.accounts) + [pscustomobject]@{ name=$n })
    $global:Cfg.active = $n; $tb.Text = ''
    Save-Cfg; Refresh-Accounts; Update-Status
}

function Get-JavaList {
    $list = New-Object System.Collections.Generic.List[string]
    $pref = [string]$global:Cfg.javaPath
    if ($pref -and (Test-Path -LiteralPath $pref)) { $list.Add($pref) }
    $pats = @((Join-Path $global:GameDir 'runtime\*\*\bin\javaw.exe'), (Join-Path $global:Root 'java\*\bin\javaw.exe'),
              (Join-Path $global:Mirror 'runtime\*\windows*\*\bin\javaw.exe'))
    if ($env:ProgramFiles) {
        foreach ($v in @('Java','Eclipse Adoptium','Microsoft','Zulu','BellSoft','Amazon Corretto')) { $pats += (Join-Path $env:ProgramFiles ($v + '\*\bin\javaw.exe')) }
    }
    if ($env:JAVA_HOME) { $pats += (Join-Path $env:JAVA_HOME 'bin\javaw.exe') }
    foreach ($p in $pats) {
        if (-not $p) { continue }
        foreach ($f in @(Get-ChildItem -Path $p -ErrorAction SilentlyContinue)) { if (-not $list.Contains($f.FullName)) { $list.Add($f.FullName) } }
    }
    $cmd = Get-Command javaw.exe -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -and -not $list.Contains($cmd.Source)) { $list.Add($cmd.Source) }
    return $list.ToArray()
}
function Get-JavaMajor { param([string]$Javaw)
    if ($global:JavaCache.ContainsKey($Javaw)) { return [int]$global:JavaCache[$Javaw] }
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'; $res = 0
    try {
        $exe = Join-Path (Split-Path -Parent $Javaw) 'java.exe'
        if (Test-Path -LiteralPath $exe) {
            $o = (& $exe -version 2>&1 | Out-String)
            if ($o -match '"(\d+)(?:\.(\d+))?') {
                $a = [int]$Matches[1]
                if ($a -eq 1 -and $Matches[2]) { $res = [int]$Matches[2] } else { $res = $a }
            }
        }
    } catch { }
    $ErrorActionPreference = $old
    $global:JavaCache[$Javaw] = $res
    return $res
}
function Select-Java { param([int]$Need)
    $c = @(Get-JavaList)
    if ($c.Count -eq 0) { return $null }
    $best = $null; $bestScore = -1; $i = 0
    foreach ($p in $c) {
        if ($i -ge 6) { break }
        $maj = Get-JavaMajor $p
        $score = 0
        if ($maj -eq $Need) { $score = 100 } elseif ($maj -ge $Need -and $maj -gt 0) { $score = 60 - ($maj - $Need) } elseif ($maj -gt 0) { $score = 10 }
        if ($i -eq 0) { $score += 5 }
        if ($score -gt $bestScore) { $bestScore = $score; $best = $p }
        $i++
    }
    if ($bestScore -lt 60) { return $null }
    return $best
}

function Get-Sha1Bytes { param([byte[]]$Bytes)
    $sha = [System.Security.Cryptography.SHA1]::Create()
    try { $h = $sha.ComputeHash($Bytes) } finally { $sha.Dispose() }
    return (($h | ForEach-Object { $_.ToString('x2') }) -join '')
}
function Reset-DL {
    $global:DL = @{
        Queue = (New-Object System.Collections.Queue)
        Active = (New-Object 'System.Collections.Generic.List[object]')
        Copy = (New-Object 'System.Collections.Generic.List[object]')
        Failed = (New-Object 'System.Collections.Generic.List[object]')
        Recent = (New-Object 'System.Collections.Generic.List[object]')
        Done=0; Total=0; BytesDone=[double]0; BytesTotal=[double]0
        Running=$false; Planned=$false; Fatal=$false; Phase='phMeta'; VersionId=''; Started=(Get-Date)
    }
    $global:Plan = @{ Natives=@(); Java=$null; Version=$null; AssetId=''; Virtual=$false; MapRes=$false; LogCfg=$null }
}
Reset-DL
function Add-Job {
    param([string]$Url,[string]$Path,[string]$Sha1,[long]$Size,[scriptblock]$Then,[string]$Kind='file',[string]$MirrorRel=$null,[switch]$Critical,[switch]$Force)
    $d = $global:DL
    $d.BytesTotal += $Size
    if (-not $Force -and (Test-Path -LiteralPath $Path)) {
        $ok = $true
        if ($Size -gt 0) { try { if ((Get-Item -LiteralPath $Path).Length -ne $Size) { $ok = $false } } catch { $ok = $false } }
        if ($ok) { $d.Done++; $d.Total++; $d.BytesDone += $Size; if ($Then) { & $Then }; return }
    }
    if ($MirrorRel) {
        $src = Join-Path $global:Mirror $MirrorRel
        if (Test-Path -LiteralPath $src) { $d.Copy.Add(@{ Src=$src; Path=$Path; Size=$Size; Then=$Then }); $d.Total++; return }
    }
    if (-not $Url) { $d.Failed.Add(@{ Path=$Path; Critical=[bool]$Critical }); $d.Total++; $d.Done++; if ($Critical) { $d.Fatal = $true }; return }
    $d.Queue.Enqueue(@{ Url=$Url; Path=$Path; Sha1=$Sha1; Size=$Size; Then=$Then; Tries=0; Kind=$Kind; Critical=[bool]$Critical; Task=$null })
    $d.Total++
}
function Update-Progress {
    $d = $global:DL
    $frac = 0.0
    if ($d.BytesTotal -gt 0) { $frac = [Math]::Min(1.0, $d.BytesDone / $d.BytesTotal) }
    $track = El 'ProgTrack'
    Anim (El 'ProgFill') $global:WID ([Math]::Max(0, $track.ActualWidth * $frac)) 200
    $now = Get-Date
    for ($i = $d.Recent.Count-1; $i -ge 0; $i--) { if (($now - $d.Recent[$i].T).TotalSeconds -gt 1.6) { $d.Recent.RemoveAt($i) } }
    $sum = 0.0
    foreach ($r in $d.Recent) { $sum += $r.B }
    $spd = $sum / 1.6
    $pct = [int]($frac * 100)
    (El 'PlayBtn').Content = ((T 'downloading') + '  ' + $pct + '%')
    $txt = (T $d.Phase) + '  •  ' + (Fmt-Size $d.BytesDone) + ' / ' + (Fmt-Size $d.BytesTotal)
    if ($spd -gt 1024) { $txt += '  •  ' + (Fmt-Size $spd) + '/s' }
    $s = El 'StatusLine'; $s.Text = $txt; $s.Foreground = Brush '#9A9A9E'
}
function Pump {
    $d = $global:DL
    if (-not $d.Running) { return }
    try {
        for ($i = $d.Active.Count-1; $i -ge 0; $i--) {
            $j = $d.Active[$i]
            if (-not $j.Task.IsCompleted) { continue }
            $d.Active.RemoveAt($i)
            $bad = $false
            if ($j.Task.IsFaulted -or $j.Task.IsCanceled) { $bad = $true }
            else {
                try {
                    $bytes = $j.Task.Result
                    if ($j.Sha1 -and [bool]$global:Cfg.verify) { if ((Get-Sha1Bytes $bytes) -ne $j.Sha1.ToLower()) { $bad = $true } }
                    if (-not $bad) {
                        $dir = Split-Path -Parent $j.Path
                        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
                        [System.IO.File]::WriteAllBytes($j.Path, $bytes)
                        $d.Done++; $d.BytesDone += $bytes.Length
                        $d.Recent.Add(@{ T=(Get-Date); B=$bytes.Length })
                        if ($j.Then) { & $j.Then }
                    }
                } catch { $bad = $true }
            }
            if ($bad) {
                $j.Tries++; $j.Task = $null
                if ($j.Tries -lt 3) { $d.Queue.Enqueue($j) }
                else { $d.Failed.Add($j); $d.Done++; if ($j.Critical) { $d.Fatal = $true } }
            }
        }
        $budget = 40MB
        while ($d.Copy.Count -gt 0 -and $budget -gt 0) {
            $c = $d.Copy[0]; $d.Copy.RemoveAt(0)
            try {
                $dir = Split-Path -Parent $c.Path
                if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
                [System.IO.File]::Copy($c.Src, $c.Path, $true)
                $len = (Get-Item -LiteralPath $c.Path).Length
                $d.Done++; $d.BytesDone += $len; $budget -= $len
                if ($c.Then) { & $c.Then }
            } catch { $d.Failed.Add(@{ Path=$c.Path; Critical=$true }); $d.Fatal = $true; $d.Done++ }
        }
        $threads = [Math]::Max(2, [int]$global:Cfg.threads)
        while ($d.Active.Count -lt $threads -and $d.Queue.Count -gt 0) {
            $j = $d.Queue.Dequeue()
            try { $j.Task = $global:Http.GetByteArrayAsync($j.Url); $d.Active.Add($j) }
            catch { $j.Tries++; if ($j.Tries -lt 3) { $d.Queue.Enqueue($j) } else { $d.Failed.Add($j); $d.Done++; if ($j.Critical) { $d.Fatal = $true } } }
        }
        Update-Progress
        if ($d.Queue.Count -eq 0 -and $d.Active.Count -eq 0 -and $d.Copy.Count -eq 0 -and $d.Planned) {
            $d.Running = $false
            $global:Timer.Stop()
            Complete-Pipeline
        }
    } catch {
        $d.Running = $false
        try { $global:Timer.Stop() } catch { }
        Fail-Pipeline $_.Exception.Messagef
    }
}
$global:Timer = New-Object System.Windows.Threading.DispatcherTimer
$global:Timer.Interval = [TimeSpan]::FromMilliseconds(60)
$global:Timer.Add_Tick({ Pump })

function Ensure-VersionJson { param([string]$Id,[scriptblock]$Then)
    $p = Join-Path $global:GameDir ('versions\' + $Id + '\' + $Id + '.json')
    if (Test-Path -LiteralPath $p) { if ($Then) { & $Then }; return }
    $mir = Join-Path $global:Mirror ('versions\' + $Id + '\' + $Id + '.json')
    $url = $null
    $e = @($global:Catalog | Where-Object { $_.Id -eq $Id })
    if ($e.Count -gt 0 -and $e[0].Url) { $url = [string]$e[0].Url }
    elseif ($global:Manifest) {
        $m = @($global:Manifest.versions | Where-Object { $_.id -eq $Id })
        if ($m.Count -gt 0) { $url = [string]$m[0].url }
    }
    Add-Job -Url $url -Path $p -Size 0 -Kind 'meta' -Critical -MirrorRel ('versions\' + $Id + '\' + $Id + '.json') -Then {
        try {
            $j = Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($j.inheritsFrom) { Ensure-VersionJson -Id ([string]$j.inheritsFrom) -Then $Then }
            elseif ($Then) { & $Then }
        } catch { if ($Then) { & $Then } }
    }.GetNewClosure()
}
function Test-Rule { param($Rules,[hashtable]$Features=@{})
    if (-not $Rules) { return $true }
    $allow = $false
    foreach ($r in @($Rules)) {
        $match = $true
        if ($r.os) {
            if ($r.os.name -and $r.os.name -ne 'windows') { $match = $false }
            if ($r.os.arch -and $r.os.arch -eq 'x86' -and [Environment]::Is64BitOperatingSystem) { $match = $false }
        }
        if ($r.features) {
            foreach ($p in $r.features.PSObject.Properties) {
                $have = $false
                if ($Features.ContainsKey($p.Name)) { $have = [bool]$Features[$p.Name] }
                if ([bool]$p.Value -ne $have) { $match = $false }
            }
        }
        if ($match) { $allow = ($r.action -eq 'allow') }
    }
    return $allow
}
function Get-MavenPath { param([string]$Name)
    $p = $Name -split ':'
    if ($p.Count -lt 3) { return $null }
    $g = $p[0] -replace '\.','/'
    $file = '{0}-{1}' -f $p[1],$p[2]
    if ($p.Count -ge 4) { $file = $file + '-' + $p[3] }
    return ('{0}/{1}/{2}/{3}.jar' -f $g,$p[1],$p[2],$file)
}
function Resolve-Version { param([string]$JsonPath,[int]$Depth=0)
    if ($Depth -gt 5) { throw 'inheritsFrom chain too deep' }
    $j = Get-Content -LiteralPath $JsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not $j.inheritsFrom) { return $j }
    $pj = Join-Path $global:GameDir ('versions\' + $j.inheritsFrom + '\' + $j.inheritsFrom + '.json')
    if (-not (Test-Path -LiteralPath $pj)) { throw ('Base version missing: ' + $j.inheritsFrom) }
    $p = Resolve-Version -JsonPath $pj -Depth ($Depth+1)
    $libs = @(); $ag = @(); $aj = @()
    if ($p.libraries) { $libs += @($p.libraries) }
    if ($j.libraries) { $libs += @($j.libraries) }
    if ($p.arguments) { if ($p.arguments.game) { $ag += @($p.arguments.game) }; if ($p.arguments.jvm) { $aj += @($p.arguments.jvm) } }
    if ($j.arguments) { if ($j.arguments.game) { $ag += @($j.arguments.game) }; if ($j.arguments.jvm) { $aj += @($j.arguments.jvm) } }
    return [pscustomobject]@{
        id=$j.id
        mainClass=$(if ($j.mainClass) { $j.mainClass } else { $p.mainClass })
        libraries=$libs
        arguments=[pscustomobject]@{ game=$ag; jvm=$aj }
        minecraftArguments=$(if ($j.minecraftArguments) { $j.minecraftArguments } else { $p.minecraftArguments })
        assetIndex=$(if ($j.assetIndex) { $j.assetIndex } else { $p.assetIndex })
        assets=$(if ($j.assets) { $j.assets } else { $p.assets })
        jar=$(if ($j.jar) { $j.jar } else { $p.jar })
        javaVersion=$(if ($j.javaVersion) { $j.javaVersion } else { $p.javaVersion })
        downloads=$p.downloads
        logging=$p.logging
    }
}
function Plan-Assets {
    $d = $global:DL
    $idxPath = Join-Path $global:GameDir ('assets\indexes\' + $global:Plan.AssetId + '.json')
    if (-not (Test-Path -LiteralPath $idxPath)) { return }
    $d.Phase = 'phAssets'
    $idx = Get-Content -LiteralPath $idxPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($idx.virtual) { $global:Plan.Virtual = $true }
    if ($idx.map_to_resources) { $global:Plan.MapRes = $true }
    foreach ($p in $idx.objects.PSObject.Properties) {
        $h = [string]$p.Value.hash
        $sz = [long]$p.Value.size
        $sub = $h.Substring(0,2)
        $rel = 'assets\objects\' + $sub + '\' + $h
        Add-Job -Url ($global:ResBase + $sub + '/' + $h) -Path (Join-Path $global:GameDir $rel) -Sha1 $h -Size $sz -Kind 'asset' -MirrorRel $rel
    }
}
function Ensure-JavaRuntime { param([int]$Need)
    $ver = 8
    if ($Need -ge 21) { $ver = 21 } elseif ($Need -ge 17) { $ver = 17 }
    $root = Join-Path $global:GameDir ('runtime\jdk' + $ver)
    $javaw = Join-Path $root 'bin\javaw.exe'
    $global:Plan.Java = $javaw
    if (Test-Path -LiteralPath $javaw) { Write-Log ('Java already present: ' + $javaw); return }
    $url = 'https://api.adoptium.net/v3/binary/latest/' + $ver + '/ga/windows/x64/jdk/hotspot/normal/eclipse'
    $zip = Join-Path $global:Root ('cache\jdk' + $ver + '.zip')
    $d = $global:DL
    $d.Phase = 'phJava'
    Write-Log ('Downloading JDK ' + $ver + ' from Adoptium')
    Add-Job -Url $url -Path $zip -Size 0 -Kind 'java' -Critical -Then {
        try {
            Write-Log 'JDK downloaded, extracting'
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            $tmp = Join-Path $global:Root ('cache\jdk' + $ver + '_x')
            if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
            [System.IO.Compression.ZipFile]::ExtractToDirectory($zip, $tmp)
            $jw = @(Get-ChildItem -Path $tmp -Recurse -Filter 'javaw.exe' -ErrorAction SilentlyContinue)
            if ($jw.Count -gt 0) {
                $srcHome = Split-Path -Parent (Split-Path -Parent $jw[0].FullName)
                if (-not (Test-Path -LiteralPath $root)) { New-Item -ItemType Directory -Path $root -Force | Out-Null }
                Copy-Item -Path (Join-Path $srcHome '*') -Destination $root -Recurse -Force
                $global:Plan.Java = (Join-Path $root 'bin\javaw.exe')
                Write-Log ('Java ' + $ver + ' ready: ' + $global:Plan.Java)
                try { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } catch { }
            } else { Write-Log 'javaw.exe not found inside JDK archive' 'ERROR' }
        } catch { Write-Log ('java extract: ' + $_.Exception.Message) 'ERROR' }
    }.GetNewClosure()
}
function Plan-Game {
    $d = $global:DL
    $id = $d.VersionId
    $jsonPath = Join-Path $global:GameDir ('versions\' + $id + '\' + $id + '.json')
    $v = Resolve-Version $jsonPath
    $global:Plan.Version = $v
    $d.Phase = 'phFiles'
    $jarId = $id
    if ($v.jar) { $jarId = [string]$v.jar }
    if ($v.downloads -and $v.downloads.client) {
        $c = $v.downloads.client
        $rel = 'versions\' + $jarId + '\' + $jarId + '.jar'
        Add-Job -Url ([string]$c.url) -Path (Join-Path $global:GameDir $rel) -Sha1 ([string]$c.sha1) -Size ([long]$c.size) -Kind 'client' -Critical -MirrorRel $rel
    }
    foreach ($lib in @($v.libraries)) {
        if (-not (Test-Rule $lib.rules)) { continue }
        $nk = $null
        if ($lib.natives -and $lib.natives.windows) { $nk = [string]$lib.natives.windows -replace '\$\{arch\}','64' }
        if ($nk) {
            if ($lib.downloads -and $lib.downloads.classifiers) {
                $cl = $lib.downloads.classifiers.$nk
                if ($cl) {
                    $rel = 'libraries\' + (([string]$cl.path) -replace '/','\')
                    $p = Join-Path $global:GameDir $rel
                    $global:Plan.Natives += $p
                    Add-Job -Url ([string]$cl.url) -Path $p -Sha1 ([string]$cl.sha1) -Size ([long]$cl.size) -Kind 'native' -Critical -MirrorRel $rel
                }
            }
            continue
        }
        $rel = $null; $url = $null; $sha = $null; $sz = 0
        if ($lib.downloads -and $lib.downloads.artifact) {
            $a = $lib.downloads.artifact
            $rel = 'libraries\' + (([string]$a.path) -replace '/','\'); $url = [string]$a.url; $sha = [string]$a.sha1; $sz = [long]$a.size
        } elseif ($lib.name) {
            $mp = Get-MavenPath ([string]$lib.name)
            if ($mp) {
                $rel = 'libraries\' + ($mp -replace '/','\')
                $base = 'https://repo.maven.apache.org/maven2/'
                if ($lib.url) { $base = [string]$lib.url }
                $url = $base.TrimEnd('/') + '/' + $mp
            }
        }
        if ($rel) { Add-Job -Url $url -Path (Join-Path $global:GameDir $rel) -Sha1 $sha -Size $sz -Kind 'lib' -Critical -MirrorRel $rel }
    }
    if ($v.logging -and $v.logging.client -and $v.logging.client.file) {
        $lf = $v.logging.client.file
        $lp = Join-Path $global:GameDir ('assets\log_configs\' + [string]$lf.id)
        $global:Plan.LogCfg = $lp
        Add-Job -Url ([string]$lf.url) -Path $lp -Sha1 ([string]$lf.sha1) -Size ([long]$lf.size) -Kind 'log' -MirrorRel ('assets\log_configs\' + [string]$lf.id)
    }
    $aid = $id
    if ($v.assetIndex -and $v.assetIndex.id) { $aid = [string]$v.assetIndex.id }
    if ($v.assets) { $aid = [string]$v.assets }
    $global:Plan.AssetId = $aid
    if ($v.assetIndex) {
        $ai = $v.assetIndex
        $rel = 'assets\indexes\' + $aid + '.json'
        Add-Job -Url ([string]$ai.url) -Path (Join-Path $global:GameDir $rel) -Sha1 ([string]$ai.sha1) -Size ([long]$ai.size) -Kind 'index' -Critical -MirrorRel $rel -Then { Plan-Assets }
    }
    $need = 8
    if ($v.javaVersion -and $v.javaVersion.majorVersion) { $need = [int]$v.javaVersion.majorVersion }
    $java = Select-Java $need
    if ($java) { $global:Plan.Java = $java } else { Ensure-JavaRuntime $need }
    $d.Planned = $true
}
function Set-BusyUI { param([bool]$Busy)
    $btn = El 'PlayBtn'
    if ($Busy) {
        $btn.IsEnabled = $false
        (El 'PlayGlow').BeginAnimation($global:OP, $null)
        Anim (El 'PlayGlow') $global:OP 0.1 240
        Anim (El 'ProgTrack') $global:OP 1 240
        $c = El 'CancelBtn'; $c.IsEnabled = $true; Anim $c $global:OP 1 240
        Anim (El 'VersionCard') $global:OP 0.45 200
        (El 'VersionCard').IsEnabled = $false
    } else {
        $btn.IsEnabled = (@($global:Catalog).Count -gt 0)
        $btn.Content = T 'play'
        Anim (El 'ProgTrack') $global:OP 0 260
        $c = El 'CancelBtn'; $c.IsEnabled = $false; Anim $c $global:OP 0 200
        Anim (El 'VersionCard') $global:OP 1 240
        (El 'VersionCard').IsEnabled = $true
        Start-Glow
    }
}
function Fail-Pipeline { param([string]$Msg)
    $global:DL.Running = $false
    try { $global:Timer.Stop() } catch { }
    Write-Log $Msg 'ERROR'
    Set-BusyUI $false
    Set-Status ((T 'dlFailed') -f $Msg) 'err'
}
function Start-Pipeline {
    if ($global:DL.Running) { return }
    Reset-DL
    $d = $global:DL
    $d.Running = $true
    $d.VersionId = [string]$global:Cfg.version
    Set-BusyUI $true
    Update-Progress
    if (Test-Path -LiteralPath $global:ManifestPath) {
        try { $global:Manifest = Get-Content -LiteralPath $global:ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $global:Manifest = $null }
    }
    $d.Phase = 'phMeta'
    Ensure-VersionJson -Id $d.VersionId -Then { Plan-Game }
    $global:Timer.Start()
}
function Extract-Natives {
    $id = [string]$global:DL.VersionId
    $nd = Join-Path $global:GameDir ('natives\' + $id)
    if (Test-Path -LiteralPath $nd) { Remove-Item -LiteralPath $nd -Recurse -Force -ErrorAction SilentlyContinue }
    New-Item -ItemType Directory -Path $nd -Force | Out-Null
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    foreach ($p in @($global:Plan.Natives)) {
        if (Test-Path -LiteralPath $p) { try { [System.IO.Compression.ZipFile]::ExtractToDirectory($p, $nd) } catch { } }
    }
    $meta = Join-Path $nd 'META-INF'
    if (Test-Path -LiteralPath $meta) { Remove-Item -LiteralPath $meta -Recurse -Force -ErrorAction SilentlyContinue }
    return $nd
}
function Complete-Pipeline {
    try {
        $d = $global:DL
        if ($d.Fatal) { Fail-Pipeline ((T 'dlFailed') -f 'critical files'); return }
        $d.Phase = 'phLaunch'
        (El 'PlayBtn').Content = T 'launching'
        Anim (El 'ProgFill') $global:WID ((El 'ProgTrack').ActualWidth) 220
                $nd = Extract-Natives
        $v = $global:Plan.Version
                $java = [string]$global:Plan.Java
        if (-not $java -or -not (Test-Path -LiteralPath $java)) {
            $found = @(Get-ChildItem -Path (Join-Path $global:GameDir 'runtime') -Recurse -Filter 'javaw.exe' -ErrorAction SilentlyContinue)
            if ($found.Count -gt 0) { $java = $found[0].FullName; $global:Plan.Java = $java }
        }
                if (-not $java -or -not (Test-Path -LiteralPath $java)) { Fail-Pipeline ('Java missing at: ' + $global:Plan.Java); return }
        $global:Cfg.javaPath = $java
        (El 'JavaBox').Text = $java
        $gameDir = $global:GameDir
        $assetsRoot = Join-Path $gameDir 'assets'
        if ($global:Plan.Virtual) {
            $vd = Join-Path $assetsRoot ('virtual\legacy')
            $idx = Get-Content -LiteralPath (Join-Path $assetsRoot ('indexes\' + $global:Plan.AssetId + '.json')) -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($p in $idx.objects.PSObject.Properties) {
                $h = [string]$p.Value.hash
                $src = Join-Path $assetsRoot ('objects\' + $h.Substring(0,2) + '\' + $h)
                $dst = Join-Path $vd (([string]$p.Name) -replace '/','\')
                if ((Test-Path -LiteralPath $src) -and -not (Test-Path -LiteralPath $dst)) {
                    $dd = Split-Path -Parent $dst
                    if (-not (Test-Path -LiteralPath $dd)) { New-Item -ItemType Directory -Path $dd -Force | Out-Null }
                    try { [System.IO.File]::Copy($src,$dst,$true) } catch { }
                }
            }
        }
        $libRoot = Join-Path $gameDir 'libraries'
        $cp = New-Object System.Collections.Generic.List[string]
        foreach ($lib in @($v.libraries)) {
            if (-not (Test-Rule $lib.rules)) { continue }
            if ($lib.natives -and $lib.natives.windows) { continue }
            $rel = $null
            if ($lib.downloads -and $lib.downloads.artifact) { $rel = ([string]$lib.downloads.artifact.path) -replace '/','\' }
            elseif ($lib.name) { $mp = Get-MavenPath ([string]$lib.name); if ($mp) { $rel = $mp -replace '/','\' } }
            if ($rel) { $p = Join-Path $libRoot $rel; if ((Test-Path -LiteralPath $p) -and -not $cp.Contains($p)) { $cp.Add($p) } }
        }
        $jarId = [string]$v.id
        if ($v.jar) { $jarId = [string]$v.jar }
        $cp.Add((Join-Path $gameDir ('versions\' + $jarId + '\' + $jarId + '.jar')))
        $features = @{ has_custom_resolution=$true; is_demo_user=$false; has_quick_plays_support=$false
                       is_quick_play_singleplayer=$false; is_quick_play_multiplayer=$false; is_quick_play_realms=$false }
        $jvm = @()
        if ($v.arguments -and $v.arguments.jvm) {
            foreach ($a in @($v.arguments.jvm)) {
                if ($a -is [string]) { $jvm += $a } elseif (Test-Rule $a.rules $features) { $jvm += @($a.value) }
            }
        }
        if ($jvm.Count -eq 0) {
            $jvm = @('-Djava.library.path=${natives_directory}','-Dminecraft.launcher.brand=${launcher_name}','-Dminecraft.launcher.version=${launcher_version}','-cp','${classpath}')
        }
        $game = @()
        if ($v.arguments -and $v.arguments.game -and @($v.arguments.game).Count -gt 0) {
            foreach ($a in @($v.arguments.game)) {
                if ($a -is [string]) { $game += $a } elseif (Test-Rule $a.rules $features) { $game += @($a.value) }
            }
        } elseif ($v.minecraftArguments) { $game = @([string]$v.minecraftArguments -split '\s+') }
        $prof = New-Profile ([string]$global:Cfg.active)
        $map = @{
            'auth_player_name'=$prof.name; 'version_name'=[string]$v.id; 'game_directory'=$gameDir; 'assets_root'=$assetsRoot
            'game_assets'=(Join-Path $assetsRoot 'virtual\legacy'); 'assets_index_name'=[string]$global:Plan.AssetId
            'auth_uuid'=$prof.uuid; 'auth_access_token'=$prof.token; 'auth_session'=$prof.token; 'auth_xuid'=$prof.xuid
            'clientid'=$prof.clientId; 'user_type'=$prof.userType; 'user_properties'='{}'; 'version_type'='Onyx'
            'natives_directory'=$nd; 'launcher_name'='Onyx'; 'launcher_version'='1.0'; 'classpath'=($cp -join ';')
            'resolution_width'=[string]$global:Cfg.width; 'resolution_height'=[string]$global:Cfg.height
        }
        if ($global:Plan.LogCfg) { $map['path'] = [string]$global:Plan.LogCfg }
        $all = @(('-Xmx' + [string]$global:Cfg.ramGb + 'G'), '-Xms512M')
        $all += @($jvm); $all += [string]$v.mainClass; $all += @($game)
        if (@($game) -notcontains '--width') { $all += @('--width',[string]$global:Cfg.width) }
        if (@($game) -notcontains '--height') { $all += @('--height',[string]$global:Cfg.height) }
        $final = @()
        foreach ($a in $all) {
            $s = [string]$a
            if ($s -like '*${path}*' -and -not $global:Plan.LogCfg) { continue }
            foreach ($k in $map.Keys) { $s = $s.Replace('${' + $k + '}', [string]$map[$k]) }
            if ($s -match '[\s"]') { $final += ('"' + ($s -replace '"','\"') + '"') } else { $final += $s }
        }
        $argLine = [string]::Join(' ', [string[]]$final)
        Set-Content -LiteralPath (Join-Path $global:Root 'run\last-launch.txt') -Value ('"' + $java + '" ' + $argLine) -Encoding UTF8
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $out = Join-Path $global:Root ('logs\game-' + $stamp + '.out.log')
        $err = Join-Path $global:Root ('logs\game-' + $stamp + '.err.log')
        $proc = Start-Process -FilePath $java -ArgumentList $argLine -WorkingDirectory $gameDir -WindowStyle Hidden -RedirectStandardOutput $out -RedirectStandardError $err -PassThru
        Start-Sleep -Milliseconds 1400
        $exited = $false
        try { $exited = $proc.HasExited } catch { }
        $global:Cfg.lastPlayed = (Get-Date).ToString('s')
        Save-Cfg
        Write-Log ('launch ' + $global:Cfg.version + ' pid=' + $proc.Id + ' jars=' + $cp.Count)
        Set-BusyUI $false
        if ($exited) {
            $tail = ''
            if (Test-Path -LiteralPath $err) { $tail = (@(Get-Content -LiteralPath $err -Tail 4 -ErrorAction SilentlyContinue) -join ' ') }
            Set-Status (((T 'closed') -f $proc.ExitCode) + ' ' + $tail) 'err'
            return
        }
        $warn = @($global:DL.Failed | Where-Object { -not $_.Critical }).Count
        if ($warn -gt 0) { Set-Status ((T 'assetsWarn') -f $warn) 'warn' } else { Set-Status ((T 'running') -f $proc.Id) 'ok' }
        if ([bool]$global:Cfg.closeAfterLaunch) { Close-Fade }
    } catch { Fail-Pipeline $_.Exception.Message }
}
function Close-Fade {
    try {
        $a = New-Object System.Windows.Media.Animation.DoubleAnimation
        $a.From = 1.0; $a.To = 0.0
        $a.Duration = New-Object System.Windows.Duration ([TimeSpan]::FromMilliseconds(200))
        $a.Add_Completed({ $global:W.Close() })
        $global:W.BeginAnimation([System.Windows.Window]::OpacityProperty, $a)
        Anim (El 'Card').RenderTransform $global:TY 8 220 0 -Ease
    } catch { $global:W.Close() }
}
function Start-Glow {
    $g = New-Object System.Windows.Media.Animation.DoubleAnimation
    $g.From = 0.16; $g.To = 0.34
    $g.Duration = New-Object System.Windows.Duration ([TimeSpan]::FromMilliseconds(2600))
    $g.AutoReverse = $true
    $g.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
    $e = New-Object System.Windows.Media.Animation.SineEase
    $e.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseInOut
    $g.EasingFunction = $e
    (El 'PlayGlow').BeginAnimation($global:OP, $g)
}
function Show-Page { param([string]$Name)
    foreach ($p in @('Play','Account','Settings')) {
        $page = El ('Page' + $p)
        $ind = El ('Ind' + $p)
        $nav = El ('Nav' + $p)
        if ($p -eq $Name) {
            $page.Visibility = 'Visible'
            Anim $page $global:OP 1 240 0 0 -Ease
            if ($page.RenderTransform) { Anim $page.RenderTransform $global:TY 0 320 9 0 -Ease }
            Anim $ind $global:OP 1 220
            $nav.Foreground = Brush '#ECECEC'
        } else {
            $page.Visibility = 'Collapsed'
            Anim $ind $global:OP 0 180
            $nav.Foreground = Brush '#9A9A9E'
        }
    }
    if ($Name -eq 'Account') { Refresh-Accounts }
}
function Apply-Lang {
    (El 'AccTitle').Text = T 'accTitle'; (El 'AccSub').Text = T 'accSub'
    (El 'AddAcc').Content = T 'add'; (El 'SetTitle').Text = T 'setTitle'
    (El 'MemLabel').Text = T 'mem'; (El 'JavaLabel').Text = T 'java'; (El 'ResLabel').Text = T 'res'
    (El 'JavaBrowse').Content = T 'browse'; (El 'DlLabel').Text = T 'dl'
    (El 'CloseLabel').Text = T 'closeAfter'; (El 'SnapLabel').Text = T 'snap'; (El 'VerifyLabel').Text = T 'verify'
    (El 'LangLabel').Text = T 'lang'; (El 'DirLabel').Text = T 'dir'
    (El 'OpenLogs').Content = T 'logs'; (El 'OpenGame').Content = T 'game'
    (El 'SetNote').Text = ((T 'note') -f $global:Root)
    (El 'DotClose').ToolTip = T 'tipClose'; (El 'DotMin').ToolTip = T 'tipMin'; (El 'DotTop').ToolTip = T 'tipTop'
    if (-not $global:DL.Running) { (El 'PlayBtn').Content = T 'play' }
    $ru = ([string]$global:Cfg.language -eq 'ru')
    (El 'LangRu').Foreground = Brush $(if ($ru) { '#10C07F' } else { '#9A9A9E' })
    (El 'LangEn').Foreground = Brush $(if ($ru) { '#9A9A9E' } else { '#10C07F' })
    $vals = @(1,2,3,4,5,6,8,10,12,16)
    $ram = El 'RamBox'; $ram.Items.Clear()
    foreach ($g in $vals) { $ram.Items.Add(((T 'gb') -f $g)) | Out-Null }
    $ix = [Array]::IndexOf($vals,[int]$global:Cfg.ramGb); if ($ix -lt 0) { $ix = 3 }
    $ram.SelectedIndex = $ix
    Fill-VersionList
    Refresh-Accounts
}

$global:Catalog = @()
$global:Latest = ''
(El 'JavaBox').Text = [string]$global:Cfg.javaPath
(El 'WBox').Text = [string]$global:Cfg.width
(El 'HBox').Text = [string]$global:Cfg.height
(El 'DirBox').Text = $global:GameDir
(El 'CloseSwitch').IsChecked = [bool]$global:Cfg.closeAfterLaunch
(El 'SnapSwitch').IsChecked = [bool]$global:Cfg.showSnapshots
(El 'VerifySwitch').IsChecked = [bool]$global:Cfg.verify
$tb = El 'ThreadBox'
foreach ($n in @(4,6,8,10,12,16,24)) { $tb.Items.Add([string]$n) | Out-Null }
$ti = @(@(4,6,8,10,12,16,24)).IndexOf([int]$global:Cfg.threads)
if ($ti -lt 0) { $ti = 3 }
$tb.SelectedIndex = $ti
Apply-Lang
Show-Page 'Play'
$global:Ready = $true
Load-Catalog
Start-Glow

(El 'CardInner').Add_SizeChanged({ Set-Clip (El 'CardInner') 9 })
(El 'NavPlay').Add_Click({ Show-Page 'Play' })
(El 'NavAccount').Add_Click({ Show-Page 'Account' })
(El 'NavSettings').Add_Click({ Show-Page 'Settings' })
(El 'DotClose').Add_Click({ $global:W.Close() })
(El 'DotMin').Add_Click({ $global:W.WindowState = 'Minimized' })
(El 'DotTop').Add_Click({
    $global:W.Topmost = -not $global:W.Topmost
    (El 'Card').BorderBrush = Brush $(if ($global:W.Topmost) { '#1D4A38' } else { '#242426' })
})
(El 'TitleBar').Add_MouseLeftButtonDown({ param($s,$e) try { $global:W.DragMove() } catch { } })
$global:GlowArea = (El 'PagePlay').Parent
$global:GlowBrush = El 'HoverBrush'
$global:GlowOn = $false
$global:GlowArea.Add_MouseEnter({
    $global:GlowOn = $true
    Anim (El 'HoverGlow') $global:OP 1 260
})
$global:GlowArea.Add_MouseLeave({
    $global:GlowOn = $false
    Anim (El 'HoverGlow') $global:OP 0 400
})
$global:GlowArea.Add_MouseMove({
    param($s,$e)
    if (-not $global:GlowOn) { return }
    try {
        $p = $e.GetPosition($global:GlowArea)
        $w = $global:GlowArea.ActualWidth; $h = $global:GlowArea.ActualHeight
        if ($w -le 0 -or $h -le 0) { return }
        $pt = New-Object System.Windows.Point(($p.X/$w), ($p.Y/$h))
        $global:GlowBrush.GradientOrigin = $pt
        $global:GlowBrush.Center = $pt
    } catch { }
})
$global:W.Add_KeyDown({ param($s,$e) if ($e.Key -eq 'Escape') { if ($global:DL.Running) { Cancel-DL } else { $global:W.Close() } } })
$global:W.Add_KeyDown({ param($s,$e) if ($e.Key -eq 'Escape') { if ($global:DL.Running) { Cancel-DL } else { $global:W.Close() } } })
(El 'VersionCard').Add_Click({ if (@($global:Catalog).Count -gt 0) { (El 'VersionPopup').IsOpen = $true } })
(El 'VersionPopup').Add_Opened({
    $pc = El 'PopCard'
    Anim $pc $global:OP 1 180 0 0 -Ease
    Anim (El 'PopShift') $global:TY 0 240 8 0 -Ease
})
(El 'VersionList').Add_SelectionChanged({
    if (-not $global:Ready) { return }
    $it = (El 'VersionList').SelectedItem
    if ($null -eq $it) { return }
    if ([string]$global:Cfg.version -ne [string]$it.Id) {
        $global:Cfg.version = [string]$it.Id
        Save-Cfg; Update-Card
        Anim (El 'VerTitle') $global:OP 1 220 0.2
    }
    (El 'VersionPopup').IsOpen = $false
})
(El 'AddAcc').Add_Click({ Add-Account })
(El 'NewNick').Add_KeyDown({ param($s,$e) if ($e.Key -eq 'Return') { Add-Account } })
(El 'RamBox').Add_SelectionChanged({ if (-not $global:Ready) { return }; $s = [string](El 'RamBox').SelectedItem; if ($s -match '(\d+)') { $global:Cfg.ramGb = [int]$Matches[1]; Save-Cfg } })
(El 'ThreadBox').Add_SelectionChanged({ if (-not $global:Ready) { return }; $s = [string](El 'ThreadBox').SelectedItem; if ($s -match '(\d+)') { $global:Cfg.threads = [int]$Matches[1]; Save-Cfg } })
(El 'JavaBox').Add_LostFocus({ $global:Cfg.javaPath = (El 'JavaBox').Text.Trim(); $global:JavaCache = @{}; Save-Cfg })
(El 'WBox').Add_LostFocus({ $w = 0; if ([int]::TryParse((El 'WBox').Text,[ref]$w)) { if ($w -ge 320) { $global:Cfg.width = $w; Save-Cfg } } })
(El 'HBox').Add_LostFocus({ $h = 0; if ([int]::TryParse((El 'HBox').Text,[ref]$h)) { if ($h -ge 240) { $global:Cfg.height = $h; Save-Cfg } } })
(El 'CloseSwitch').Add_Checked({ $global:Cfg.closeAfterLaunch = $true; Save-Cfg })
(El 'CloseSwitch').Add_Unchecked({ $global:Cfg.closeAfterLaunch = $false; Save-Cfg })
(El 'SnapSwitch').Add_Checked({ $global:Cfg.showSnapshots = $true; Save-Cfg; if ($global:Manifest) { Build-Catalog $global:Manifest } })
(El 'SnapSwitch').Add_Unchecked({ $global:Cfg.showSnapshots = $false; Save-Cfg; if ($global:Manifest) { Build-Catalog $global:Manifest } })
(El 'VerifySwitch').Add_Checked({ $global:Cfg.verify = $true; Save-Cfg })
(El 'VerifySwitch').Add_Unchecked({ $global:Cfg.verify = $false; Save-Cfg })
(El 'LangEn').Add_Click({ $global:Cfg.language = 'en'; Save-Cfg; Apply-Lang })
(El 'LangRu').Add_Click({ $global:Cfg.language = 'ru'; Save-Cfg; Apply-Lang })
(El 'JavaBrowse').Add_Click({
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Filter = 'javaw.exe|javaw.exe|All files|*.*'
    if ($dlg.ShowDialog()) { (El 'JavaBox').Text = $dlg.FileName; $global:Cfg.javaPath = $dlg.FileName; $global:JavaCache = @{}; Save-Cfg }
})
(El 'OpenLogs').Add_Click({ Start-Process explorer.exe -ArgumentList ('"' + (Join-Path $global:Root 'logs') + '"') })
(El 'OpenGame').Add_Click({ Start-Process explorer.exe -ArgumentList ('"' + $global:GameDir + '"') })
function Cancel-DL {
    if (-not $global:DL.Running) { return }
    $global:DL.Running = $false
    try { $global:Timer.Stop() } catch { }
    try { $global:Http.CancelPendingRequests() } catch { }
    Reset-DL
    Set-BusyUI $false
    Anim (El 'ProgFill') $global:WID 0 260
    Set-Status (T 'cancelled') 'warn'
}
(El 'CancelBtn').Add_Click({ Cancel-DL })
(El 'PlayBtn').Add_Click({
    try {
        if (@($global:Catalog).Count -eq 0) { Load-Catalog; return }
        if (-not $global:Cfg.active) { Show-Page 'Account'; return }
        Start-Pipeline
    } catch { Fail-Pipeline $_.Exception.Message }
})
$global:W.Add_Loaded({
    Set-Clip (El 'CardInner') 9
    $f = New-Object System.Windows.Media.Animation.DoubleAnimation
    $f.From = 0.0; $f.To = 1.0
    $f.Duration = New-Object System.Windows.Duration ([TimeSpan]::FromMilliseconds(240))
    $global:W.BeginAnimation([System.Windows.Window]::OpacityProperty, $f)
    Anim (El 'Card').RenderTransform $global:TY 0 380 12 0 -Ease
    Anim (El 'NavAccount') $global:OP 1 300 0 90 -Ease
    Anim (El 'NavPlay') $global:OP 1 300 0 150 -Ease
    Anim (El 'NavSettings') $global:OP 1 300 0 210 -Ease
    Anim (El 'PlayCluster') $global:OP 1 340 0 260 -Ease
    Anim (El 'ClusterShift') $global:TY 0 420 14 260 -Ease
    $a1 = New-Object System.Windows.Media.Animation.DoubleAnimation
    $a1.From = 0; $a1.To = 46; $a1.Duration = New-Object System.Windows.Duration ([TimeSpan]::FromSeconds(17))
    $a1.AutoReverse = $true; $a1.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
    (El 'Amb1').BeginAnimation($global:TX, $a1)
    $a2 = New-Object System.Windows.Media.Animation.DoubleAnimation
    $a2.From = 0; $a2.To = -38; $a2.Duration = New-Object System.Windows.Duration ([TimeSpan]::FromSeconds(23))
    $a2.AutoReverse = $true; $a2.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
    (El 'Amb2').BeginAnimation($global:TY, $a2)
})
$global:W.Add_Closing({
    try { $global:Timer.Stop(); $global:CatTimer.Stop(); $global:Http.CancelPendingRequests(); $global:Http.Dispose() } catch { }
    Save-Cfg
})
Write-Log ('Onyx started at ' + $global:Root)
[void]$global:W.ShowDialog()

} catch {
    Write-Log $_.Exception.Message 'FATAL'
    try { [void][System.Windows.MessageBox]::Show($_.Exception.Message,'Onyx - error','OK','Error') }
    catch { Write-Host ('Onyx error: ' + $_.Exception.Message) -ForegroundColor Red }
}