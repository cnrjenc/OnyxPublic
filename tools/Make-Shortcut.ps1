# Onyx Launcher - ярлык для запуска в один клик.
# По умолчанию ярлык создаётся внутри папки лаунчера (C:\Onyx\Onyx.lnk).
# Ключ -Desktop добавляет копию на рабочий стол (единственный файл вне C:\Onyx, только по явному запросу).
param([switch]$Desktop)

$Root = Split-Path -Parent $PSScriptRoot
$target = Join-Path $Root 'Onyx.bat'
$ico = Join-Path $Root 'assets\Onyx.ico'
$ws = New-Object -ComObject WScript.Shell

function New-OnyxShortcut {
    param([string]$Path)
    $sc = $ws.CreateShortcut($Path)
    $sc.TargetPath = $target
    $sc.WorkingDirectory = $Root
    $sc.Description = 'Onyx Launcher'
    $sc.WindowStyle = 7
    if (Test-Path -LiteralPath $ico) { $sc.IconLocation = $ico + ',0' }
    $sc.Save()
    Write-Host ('Ярлык создан: ' + $Path)
}

New-OnyxShortcut -Path (Join-Path $Root 'Onyx.lnk')
if ($Desktop) {
    $d = [Environment]::GetFolderPath('Desktop')
    New-OnyxShortcut -Path (Join-Path $d 'Onyx.lnk')
}
