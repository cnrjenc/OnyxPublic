# Onyx Launcher 0.1.0
# Минималистичный лаунчер Minecraft. Все файлы создаются только внутри папки лаунчера (C:\Onyx).
# Запуск: Onyx.bat (тихо) или Onyx-Debug.bat (с консолью для диагностики).

$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
if (-not $Root) { $Root = Split-Path -Parent $MyInvocation.MyCommand.Definition }

foreach ($d in @('logs', 'run', 'game')) {
    $p = Join-Path $Root $d
    if (-not (Test-Path -LiteralPath $p)) { New-Item -ItemType Directory -Path $p -Force | Out-Null }
}

. (Join-Path $Root 'core\Config.ps1')
. (Join-Path $Root 'core\Environment.ps1')
. (Join-Path $Root 'core\Auth.ps1')
. (Join-Path $Root 'core\Launch.ps1')

try {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
    [xml]$xml = Get-Content -LiteralPath (Join-Path $Root 'ui\Onyx.xaml') -Raw -Encoding UTF8
    $reader = New-Object System.Xml.XmlNodeReader $xml
    $Window = [Windows.Markup.XamlReader]::Load($reader)
} catch {
    Write-OnyxLog -Root $Root -Message ('UI init failed: ' + $_.Exception.Message) -Level 'ERROR'
    Write-Host ('Onyx: ошибка загрузки интерфейса: ' + $_.Exception.Message) -ForegroundColor Red
    exit 1
}

$script:Root = $Root
$script:Window = $Window
$script:Cfg = Get-OnyxConfig -Root $Root
$script:Versions = @()
$script:JavaList = @()
$script:Brush = New-Object System.Windows.Media.BrushConverter

function Set-OnyxStatus {
    param([string]$Text, [string]$Kind = 'dim')
    $hex = '#8A8A8E'
    if ($Kind -eq 'ok') { $hex = '#01AA6F' }
    elseif ($Kind -eq 'err') { $hex = '#E5484D' }
    elseif ($Kind -eq 'warn') { $hex = '#E2A03F' }
    $b = $script:Brush.ConvertFromString($hex)
    $t = $script:Window.FindName('StatusText'); $t.Text = $Text; $t.Foreground = $b
    $script:Window.FindName('StateDot').Background = $b
    $script:Window.FindName('FooterStatus').Text = $Text
}

function Update-OnyxLogView {
    $parts = @()
    $lf = Join-Path $script:Root 'logs\launcher.log'
    if (Test-Path -LiteralPath $lf) {
        $parts += '--- launcher.log ---'
        $parts += @(Get-Content -LiteralPath $lf -Tail 60 -Encoding UTF8 -ErrorAction SilentlyContinue)
    }
    $lastErr = Get-ChildItem -Path (Join-Path $script:Root 'logs') -Filter 'game-*.err.log' -ErrorAction SilentlyContinue |
               Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($lastErr -and $lastErr.Length -gt 0) {
        $parts += ''
        $parts += ('--- ' + $lastErr.Name + ' ---')
        $parts += @(Get-Content -LiteralPath $lastErr.FullName -Tail 80 -ErrorAction SilentlyContinue)
    }
    $gl = Join-Path $script:Cfg.gameDir 'logs\latest.log'
    if (Test-Path -LiteralPath $gl) {
        $parts += ''
        $parts += '--- game logs\latest.log ---'
        $parts += @(Get-Content -LiteralPath $gl -Tail 80 -ErrorAction SilentlyContinue)
    }
    $box = $script:Window.FindName('LogBox')
    $box.Text = ($parts -join [Environment]::NewLine)
    $box.ScrollToEnd()
}

function Show-OnyxPanel {
    param([string]$Name)
    foreach ($p in @('Play', 'Settings', 'Log')) {
        $panel = $script:Window.FindName('Panel' + $p)
        $nav = $script:Window.FindName('Nav' + $p)
        if ($p -eq $Name) {
            $panel.Visibility = 'Visible'
            $nav.Background = $script:Brush.ConvertFromString('#26262A')
            $nav.Foreground = $script:Brush.ConvertFromString('#ECECEC')
        } else {
            $panel.Visibility = 'Collapsed'
            $nav.Background = [System.Windows.Media.Brushes]::Transparent
            $nav.Foreground = $script:Brush.ConvertFromString('#8A8A8E')
        }
    }
    if ($Name -eq 'Log') { Update-OnyxLogView }
}

function Update-OnyxVersions {
    $script:Versions = @(Get-OnyxVersionList -Config $script:Cfg)
    $box = $script:Window.FindName('VersionBox')
    $box.Items.Clear()
    foreach ($v in $script:Versions) { [void]$box.Items.Add([string]$v.Id) }
    if ($box.Items.Count -gt 0) {
        $i = $box.Items.IndexOf([string]$script:Cfg.version)
        if ($i -lt 0) { $i = 0 }
        $box.SelectedIndex = $i
    }
}

function Update-OnyxJava {
    $script:JavaList = @(Get-OnyxJavaCandidates -Root $script:Root -Preferred $script:Cfg.javaPath)
    $jb = $script:Window.FindName('JavaBox')
    if ($script:JavaList.Count -gt 0) { $jb.Text = $script:JavaList[0] } else { $jb.Text = '' }
}

# --- первичное заполнение интерфейса ---
$Window.FindName('NickBox').Text = [string]$script:Cfg.nickname
$ramValues = @(1, 2, 3, 4, 5, 6, 8, 10, 12, 16)
$ramBox = $Window.FindName('RamBox')
foreach ($g in $ramValues) { [void]$ramBox.Items.Add(([string]$g + ' ГБ')) }
$ramIdx = [Array]::IndexOf($ramValues, [int]$script:Cfg.ramGb)
if ($ramIdx -lt 0) { $ramIdx = 3 }
$ramBox.SelectedIndex = $ramIdx
$Window.FindName('WBox').Text = [string]$script:Cfg.width
$Window.FindName('HBox').Text = [string]$script:Cfg.height
$Window.FindName('GameDirBox').Text = [string]$script:Cfg.gameDir
$Window.FindName('FooterRight').Text = $Root
Update-OnyxVersions
Update-OnyxJava
Show-OnyxPanel -Name 'Play'

# --- навигация ---
$Window.FindName('NavPlay').Add_Click({ Show-OnyxPanel -Name 'Play' })
$Window.FindName('NavSettings').Add_Click({ Show-OnyxPanel -Name 'Settings' })
$Window.FindName('NavLog').Add_Click({ Show-OnyxPanel -Name 'Log' })

# --- окно ---
$Window.FindName('MinBtn').Add_Click({ $script:Window.WindowState = 'Minimized' })
$Window.FindName('MaxBtn').Add_Click({
    if ($script:Window.WindowState -eq 'Maximized') {
        $script:Window.WindowState = 'Normal'
    } else {
        $wa = [System.Windows.SystemParameters]::WorkArea
        $script:Window.MaxHeight = $wa.Height + 8
        $script:Window.MaxWidth = $wa.Width + 8
        $script:Window.WindowState = 'Maximized'
    }
})
$Window.FindName('CloseBtn').Add_Click({ $script:Window.Close() })
$Window.FindName('HeaderBar').Add_MouseLeftButtonDown({
    param($s, $e)
    try {
        if ($e.ClickCount -eq 2) {
            if ($script:Window.WindowState -eq 'Maximized') { $script:Window.WindowState = 'Normal' }
            else { $script:Window.WindowState = 'Maximized' }
        } else { $script:Window.DragMove() }
    } catch { }
})

# --- настройки ---
$Window.FindName('JavaBrowse').Add_Click({
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Filter = 'javaw.exe|javaw.exe|All files|*.*'
    $dlg.Title = 'Укажите javaw.exe'
    if ($dlg.ShowDialog()) { $script:Window.FindName('JavaBox').Text = $dlg.FileName }
})
$Window.FindName('SaveBtn').Add_Click({
    try {
        $script:Cfg.nickname = $script:Window.FindName('NickBox').Text.Trim()
        $sel = [string]$script:Window.FindName('RamBox').SelectedItem
        if ($sel -match '(\d+)') { $script:Cfg.ramGb = [int]$Matches[1] }
        $script:Cfg.javaPath = $script:Window.FindName('JavaBox').Text.Trim()
        $w = 0; $h = 0
        if ([int]::TryParse($script:Window.FindName('WBox').Text, [ref]$w)) { if ($w -ge 320) { $script:Cfg.width = $w } }
        if ([int]::TryParse($script:Window.FindName('HBox').Text, [ref]$h)) { if ($h -ge 240) { $script:Cfg.height = $h } }
        $vb = $script:Window.FindName('VersionBox')
        if ($vb.SelectedItem) { $script:Cfg.version = [string]$vb.SelectedItem }
        Save-OnyxConfig -Root $script:Root -Config $script:Cfg
        $script:Window.FindName('SettingsStatus').Text = 'Сохранено: ' + (Join-Path $script:Root 'config.json')
        Set-OnyxStatus 'Настройки сохранены' 'ok'
    } catch {
        $script:Window.FindName('SettingsStatus').Text = $_.Exception.Message
        Set-OnyxStatus $_.Exception.Message 'err'
    }
})

# --- журнал ---
$Window.FindName('LogRefresh').Add_Click({ Update-OnyxLogView })
$Window.FindName('LogFolder').Add_Click({
    $d = Join-Path $script:Root 'logs'
    if (Test-Path -LiteralPath $d) { Start-Process explorer.exe -ArgumentList ('"' + $d + '"') }
})

# --- запуск игры ---
$Window.FindName('PlayBtn').Add_Click({
    try {
        $nick = $script:Window.FindName('NickBox').Text.Trim()
        if ($nick -notmatch '^[A-Za-z0-9_]{3,16}$') { Set-OnyxStatus 'Ник: 3-16 символов, латиница, цифры, _' 'warn'; return }
        $vb = $script:Window.FindName('VersionBox')
        if (-not $vb.SelectedItem) { Set-OnyxStatus 'Версии не найдены. Установите Minecraft официальным лаунчером.' 'warn'; return }
        $id = [string]$vb.SelectedItem
        $info = @($script:Versions | Where-Object { $_.Id -eq $id })[0]
        $java = $script:Window.FindName('JavaBox').Text.Trim()
        if (-not $java -or -not (Test-Path -LiteralPath $java)) { Set-OnyxStatus 'Java не найдена. Укажите javaw.exe в настройках.' 'err'; return }

        $script:Cfg.nickname = $nick
        $script:Cfg.version = $id
        $script:Cfg.javaPath = $java
        Save-OnyxConfig -Root $script:Root -Config $script:Cfg

        Set-OnyxStatus 'Подготовка файлов...' 'dim'
        $prof = New-OnyxOfflineProfile -Nickname $nick
        $res = Start-OnyxGame -Root $script:Root -Config $script:Cfg -VersionInfo $info -JavaPath $java -PlayerProfile $prof
        Write-OnyxLog -Root $script:Root -Message ('launch ' + $id + ' pid=' + $res.Process.Id + ' jars=' + $res.Jars)
        if ($res.Exited) {
            $tail = ''
            if (Test-Path -LiteralPath $res.ErrLog) {
                $tail = (@(Get-Content -LiteralPath $res.ErrLog -Tail 5 -ErrorAction SilentlyContinue) -join ' ')
            }
            Set-OnyxStatus ('Игра закрылась сразу (код ' + $res.ExitCode + '). ' + $tail) 'err'
        } else {
            Set-OnyxStatus ('Игра запущена, PID ' + $res.Process.Id) 'ok'
        }
        Update-OnyxLogView
    } catch {
        Write-OnyxLog -Root $script:Root -Message $_.Exception.Message -Level 'ERROR'
        Set-OnyxStatus $_.Exception.Message 'err'
    }
})

$Window.Add_Closing({
    try {
        $script:Cfg.nickname = $script:Window.FindName('NickBox').Text.Trim()
        Save-OnyxConfig -Root $script:Root -Config $script:Cfg
    } catch { }
})

# --- стартовый статус ---
if ($script:Versions.Count -eq 0) {
    Set-OnyxStatus 'Версии Minecraft не найдены. Запустите официальный лаунчер хотя бы один раз.' 'warn'
} elseif ($script:JavaList.Count -eq 0) {
    Set-OnyxStatus 'Java не найдена. Укажите javaw.exe в настройках.' 'warn'
} else {
    Set-OnyxStatus ('Готов к запуску: версий ' + $script:Versions.Count + ', Java найдена') 'ok'
}
Write-OnyxLog -Root $Root -Message ('Onyx 0.1.0 started at ' + $Root)

[void]$Window.ShowDialog()
