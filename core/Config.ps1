# Onyx Launcher - конфигурация. Всё хранится только внутри папки лаунчера (C:\Onyx).

function Get-OnyxConfig {
    param([string]$Root)
    $def = [ordered]@{
        nickname          = 'Player'
        version           = ''
        ramGb             = 4
        javaPath          = ''
        width             = 854
        height            = 480
        gameDir           = (Join-Path $Root 'game')
        minecraftDir      = (Join-Path $env:APPDATA '.minecraft')
        microsoftClientId = ''
        accountType       = 'offline'
        autoLaunch        = $true
        autoLaunchDelay   = 2
        afterLaunch       = 'minimize'
    }
    $path = Join-Path $Root 'config.json'
    if (Test-Path -LiteralPath $path) {
        try {
            $j = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($k in @($def.Keys)) {
                if (($j.PSObject.Properties.Name -contains $k) -and ($null -ne $j.$k)) { $def[$k] = $j.$k }
            }
        } catch { }
    }
    return [pscustomobject]$def
}

function Save-OnyxConfig {
    param([string]$Root, $Config)
    $path = Join-Path $Root 'config.json'
    $Config | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $path -Encoding UTF8
}

function Write-OnyxLog {
    param([string]$Root, [string]$Message, [string]$Level = 'INFO')
    $dir = Join-Path $Root 'logs'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    Add-Content -LiteralPath (Join-Path $dir 'launcher.log') -Value $line -Encoding UTF8
}
