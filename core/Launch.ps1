# Onyx Launcher - сборка команды запуска и старт игры.
# Читает файлы установленного Minecraft (только чтение), пишет исключительно внутрь C:\Onyx.

function Test-OnyxRule {
    param($Rules, [hashtable]$Features = @{})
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

function Convert-OnyxMavenPath {
    param([string]$Name)
    $p = $Name -split ':'
    if ($p.Count -lt 3) { return $null }
    $g = $p[0] -replace '\.', '/'
    $file = '{0}-{1}' -f $p[1], $p[2]
    if ($p.Count -ge 4) { $file = $file + '-' + $p[3] }
    return ('{0}/{1}/{2}/{3}.jar' -f $g, $p[1], $p[2], $file)
}

function Start-OnyxGame {
    param([string]$Root, $Config, $VersionInfo, [string]$JavaPath, $PlayerProfile)

    $stamp   = Get-Date -Format 'yyyyMMdd-HHmmss'
    $logDir  = Join-Path $Root 'logs'
    $runDir  = Join-Path $Root 'run'
    $gameDir = $Config.gameDir
    foreach ($d in @($logDir, $runDir, $gameDir)) {
        if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    }

    $v = Resolve-OnyxVersion -JsonPath $VersionInfo.Json
    $mcDir = $Config.minecraftDir
    $libRoots = @((Join-Path $gameDir 'libraries'), (Join-Path $mcDir 'libraries'))
    $assetsRoot = Join-Path $mcDir 'assets'
    $nativesDir = Join-Path $gameDir ('natives\' + $v.id)
    if (Test-Path -LiteralPath $nativesDir) { Remove-Item -LiteralPath $nativesDir -Recurse -Force -ErrorAction SilentlyContinue }
    New-Item -ItemType Directory -Path $nativesDir -Force | Out-Null
    Add-Type -AssemblyName System.IO.Compression.FileSystem

    $cp = New-Object System.Collections.Generic.List[string]
    $missing = New-Object System.Collections.Generic.List[string]

    foreach ($lib in @($v.libraries)) {
        if (-not (Test-OnyxRule -Rules $lib.rules)) { continue }
        $nativeKey = $null
        if ($lib.natives -and $lib.natives.windows) { $nativeKey = [string]$lib.natives.windows -replace '\$\{arch\}', '64' }
        if ($nativeKey) {
            if ($lib.downloads -and $lib.downloads.classifiers) {
                $cl = $lib.downloads.classifiers.$nativeKey
                if ($cl) {
                    $njar = $null
                    foreach ($r in $libRoots) {
                        $t = Join-Path $r ($cl.path -replace '/', '\')
                        if (Test-Path -LiteralPath $t) { $njar = $t; break }
                    }
                    if ($njar) {
                        try { [System.IO.Compression.ZipFile]::ExtractToDirectory($njar, $nativesDir) } catch { }
                    } else { $missing.Add($cl.path) }
                }
            }
            continue
        }
        $rel = $null; $url = $null
        if ($lib.downloads -and $lib.downloads.artifact) {
            $rel = $lib.downloads.artifact.path
            $url = $lib.downloads.artifact.url
        } elseif ($lib.name) {
            $rel = Convert-OnyxMavenPath -Name $lib.name
            if ($rel -and $lib.url) { $url = ([string]$lib.url).TrimEnd('/') + '/' + $rel }
        }
        if (-not $rel) { continue }
        $found = $null
        foreach ($r in $libRoots) {
            $t = Join-Path $r ($rel -replace '/', '\')
            if (Test-Path -LiteralPath $t) { $found = $t; break }
        }
        if (-not $found -and $url) {
            $dst = Join-Path (Join-Path $gameDir 'libraries') ($rel -replace '/', '\')
            try {
                $dd = Split-Path -Parent $dst
                if (-not (Test-Path -LiteralPath $dd)) { New-Item -ItemType Directory -Path $dd -Force | Out-Null }
                Invoke-WebRequest -Uri $url -OutFile $dst -UseBasicParsing -TimeoutSec 60
                if (Test-Path -LiteralPath $dst) { $found = $dst }
            } catch { }
        }
        if ($found) { if (-not $cp.Contains($found)) { $cp.Add($found) } } else { $missing.Add($rel) }
    }

    $meta = Join-Path $nativesDir 'META-INF'
    if (Test-Path -LiteralPath $meta) { Remove-Item -LiteralPath $meta -Recurse -Force -ErrorAction SilentlyContinue }

    $jarId = $v.id
    if ($v.jar) { $jarId = $v.jar }
    $clientJar = $null
    foreach ($vr in @((Join-Path $gameDir 'versions'), (Join-Path $mcDir 'versions'))) {
        $t = Join-Path $vr ($jarId + '\' + $jarId + '.jar')
        if (Test-Path -LiteralPath $t) { $clientJar = $t; break }
    }
    if ($clientJar) { $cp.Add($clientJar) } else { $missing.Add('versions/' + $jarId + '/' + $jarId + '.jar') }

    $assetId = $v.id
    if ($v.assetIndex -and $v.assetIndex.id) { $assetId = $v.assetIndex.id }
    if ($v.assets) { $assetId = $v.assets }
    $indexFile = Join-Path $assetsRoot ('indexes\' + $assetId + '.json')
    if (-not (Test-Path -LiteralPath $indexFile)) { $missing.Add('assets/indexes/' + $assetId + '.json') }

    if ($missing.Count -gt 0) {
        $show = @($missing | Select-Object -First 5) -join ', '
        throw ('Не хватает ' + $missing.Count + ' файлов игры (' + $show + '). Запустите один раз официальный лаунчер Minecraft, чтобы он их скачал.')
    }

    $features = @{
        has_custom_resolution = $true; is_demo_user = $false; has_quick_plays_support = $false
        is_quick_play_singleplayer = $false; is_quick_play_multiplayer = $false; is_quick_play_realms = $false
    }
    $jvm = @()
    if ($v.arguments -and $v.arguments.jvm) {
        foreach ($a in @($v.arguments.jvm)) {
            if ($a -is [string]) { $jvm += $a }
            elseif (Test-OnyxRule -Rules $a.rules -Features $features) { $jvm += @($a.value) }
        }
    }
    if ($jvm.Count -eq 0) {
        $jvm = @('-Djava.library.path=${natives_directory}', '-Dminecraft.launcher.brand=${launcher_name}',
                 '-Dminecraft.launcher.version=${launcher_version}', '-cp', '${classpath}')
    }
    $game = @()
    if ($v.arguments -and $v.arguments.game -and @($v.arguments.game).Count -gt 0) {
        foreach ($a in @($v.arguments.game)) {
            if ($a -is [string]) { $game += $a }
            elseif (Test-OnyxRule -Rules $a.rules -Features $features) { $game += @($a.value) }
        }
    } elseif ($v.minecraftArguments) {
        $game = @([string]$v.minecraftArguments -split '\s+')
    }

    $map = @{
        'auth_player_name'   = $PlayerProfile.name
        'version_name'       = $v.id
        'game_directory'     = $gameDir
        'assets_root'        = $assetsRoot
        'game_assets'        = (Join-Path $assetsRoot 'virtual\legacy')
        'assets_index_name'  = $assetId
        'auth_uuid'          = $PlayerProfile.uuid
        'auth_access_token'  = $PlayerProfile.token
        'auth_xuid'          = $PlayerProfile.xuid
        'clientid'           = $PlayerProfile.clientId
        'user_type'          = $PlayerProfile.userType
        'user_properties'    = '{}'
        'version_type'       = 'Onyx'
        'natives_directory'  = $nativesDir
        'launcher_name'      = 'Onyx'
        'launcher_version'   = '0.1.0'
        'classpath'          = ($cp -join ';')
        'resolution_width'   = [string]$Config.width
        'resolution_height'  = [string]$Config.height
    }

    $all = @()
    $all += ('-Xmx' + [string]$Config.ramGb + 'G')
    $all += '-Xms512M'
    $all += @($jvm)
    $all += [string]$v.mainClass
    $all += @($game)
    if (@($game) -notcontains '--width') { $all += @('--width', [string]$Config.width) }
    if (@($game) -notcontains '--height') { $all += @('--height', [string]$Config.height) }

    $final = @()
    foreach ($a in $all) {
        $s = [string]$a
        foreach ($k in $map.Keys) { $s = $s.Replace('${' + $k + '}', [string]$map[$k]) }
        if ($s -match '[\s"]') { $final += ('"' + ($s -replace '"', '\"') + '"') } else { $final += $s }
    }
    $argLine = [string]::Join(' ', [string[]]$final)

    $cmdFile = Join-Path $runDir 'last-launch.txt'
    Set-Content -LiteralPath $cmdFile -Value ('"' + $JavaPath + '" ' + $argLine) -Encoding UTF8
    $out = Join-Path $logDir ('game-' + $stamp + '.out.log')
    $err = Join-Path $logDir ('game-' + $stamp + '.err.log')

    $proc = Start-Process -FilePath $JavaPath -ArgumentList $argLine -WorkingDirectory $gameDir `
                          -WindowStyle Hidden -RedirectStandardOutput $out -RedirectStandardError $err -PassThru
    Start-Sleep -Milliseconds 900
    $exited = $false
    try { $exited = $proc.HasExited } catch { }
    return [pscustomobject]@{
        Process = $proc; Log = $out; ErrLog = $err; Command = $cmdFile; Exited = $exited
        ExitCode = $(if ($exited) { $proc.ExitCode } else { $null })
        Natives = $nativesDir; Jars = $cp.Count
    }
}
