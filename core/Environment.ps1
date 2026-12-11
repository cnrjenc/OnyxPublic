# Onyx Launcher - поиск Java и установленных версий Minecraft.

function Get-OnyxJavaCandidates {
    param([string]$Root, [string]$Preferred)
    $list = New-Object System.Collections.Generic.List[string]
    if ($Preferred -and (Test-Path -LiteralPath $Preferred)) { $list.Add($Preferred) }
    $patterns = @(
        (Join-Path $Root 'java\*\bin\javaw.exe'),
        (Join-Path $Root 'java\*\*\bin\javaw.exe'),
        (Join-Path $env:APPDATA '.minecraft\runtime\*\windows*\*\bin\javaw.exe'),
        (Join-Path $env:APPDATA '.minecraft\runtime\*\*\*\bin\javaw.exe'),
        (Join-Path $env:ProgramFiles 'Java\*\bin\javaw.exe'),
        (Join-Path $env:ProgramFiles 'Eclipse Adoptium\*\bin\javaw.exe'),
        (Join-Path $env:ProgramFiles 'Microsoft\*\bin\javaw.exe'),
        (Join-Path $env:ProgramFiles 'Zulu\*\bin\javaw.exe')
    )
    if ($env:JAVA_HOME) { $patterns += (Join-Path $env:JAVA_HOME 'bin\javaw.exe') }
    $pf86 = ${env:ProgramFiles(x86)}
    if ($pf86) { $patterns += (Join-Path $pf86 'Java\*\bin\javaw.exe') }
    foreach ($p in $patterns) {
        foreach ($f in @(Get-ChildItem -Path $p -ErrorAction SilentlyContinue)) {
            if (-not $list.Contains($f.FullName)) { $list.Add($f.FullName) }
        }
    }
    $cmd = Get-Command javaw.exe -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -and -not $list.Contains($cmd.Source)) { $list.Add($cmd.Source) }
    return $list.ToArray()
}

function Get-OnyxJavaMajor {
    param([string]$JavawPath)
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $exe = Join-Path (Split-Path -Parent $JavawPath) 'java.exe'
        if (Test-Path -LiteralPath $exe) {
            $out = (& $exe -version 2>&1 | Out-String)
            if ($out -match '"(\d+)(?:\.(\d+))?') {
                $a = [int]$Matches[1]
                if ($a -eq 1 -and $Matches[2]) { $ErrorActionPreference = $old; return [int]$Matches[2] }
                $ErrorActionPreference = $old; return $a
            }
        }
    } catch { }
    $ErrorActionPreference = $old
    return 0
}

function Get-OnyxVersionList {
    param($Config)
    $roots = @()
    if ($Config.minecraftDir) { $roots += (Join-Path $Config.minecraftDir 'versions') }
    if ($Config.gameDir) { $roots += (Join-Path $Config.gameDir 'versions') }
    $out = @()
    foreach ($r in $roots) {
        if (-not (Test-Path -LiteralPath $r)) { continue }
        foreach ($d in @(Get-ChildItem -LiteralPath $r -Directory -ErrorAction SilentlyContinue)) {
            $json = Join-Path $d.FullName ($d.Name + '.json')
            if (-not (Test-Path -LiteralPath $json)) { continue }
            try {
                $j = Get-Content -LiteralPath $json -Raw -Encoding UTF8 | ConvertFrom-Json
                $kind = 'release'
                if ($j.inheritsFrom) { $kind = 'modded' } elseif ($j.type) { $kind = [string]$j.type }
                $jm = 8
                if ($j.javaVersion -and $j.javaVersion.majorVersion) { $jm = [int]$j.javaVersion.majorVersion }
                $out += [pscustomobject]@{ Id = $d.Name; Json = $json; Kind = $kind; Inherits = $j.inheritsFrom; JavaMajor = $jm }
            } catch { }
        }
    }
    return @($out | Sort-Object Id -Unique)
}

function Resolve-OnyxVersion {
    param([string]$JsonPath, [int]$Depth = 0)
    if ($Depth -gt 5) { throw 'Слишком глубокая цепочка inheritsFrom' }
    $j = Get-Content -LiteralPath $JsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not $j.inheritsFrom) { return $j }
    $versionsDir = Split-Path -Parent (Split-Path -Parent $JsonPath)
    $parentJson = Join-Path $versionsDir (Join-Path $j.inheritsFrom ($j.inheritsFrom + '.json'))
    if (-not (Test-Path -LiteralPath $parentJson)) { throw ('Не найдена базовая версия: ' + $j.inheritsFrom) }
    $p = Resolve-OnyxVersion -JsonPath $parentJson -Depth ($Depth + 1)
    $libs = @()
    if ($p.libraries) { $libs += @($p.libraries) }
    if ($j.libraries) { $libs += @($j.libraries) }
    $ag = @(); $aj = @()
    if ($p.arguments) {
        if ($p.arguments.game) { $ag += @($p.arguments.game) }
        if ($p.arguments.jvm) { $aj += @($p.arguments.jvm) }
    }
    if ($j.arguments) {
        if ($j.arguments.game) { $ag += @($j.arguments.game) }
        if ($j.arguments.jvm) { $aj += @($j.arguments.jvm) }
    }
    return [pscustomobject]@{
        id                 = $j.id
        mainClass          = $(if ($j.mainClass) { $j.mainClass } else { $p.mainClass })
        libraries          = $libs
        arguments          = [pscustomobject]@{ game = $ag; jvm = $aj }
        minecraftArguments = $(if ($j.minecraftArguments) { $j.minecraftArguments } else { $p.minecraftArguments })
        assetIndex         = $(if ($j.assetIndex) { $j.assetIndex } else { $p.assetIndex })
        assets             = $(if ($j.assets) { $j.assets } else { $p.assets })
        jar                = $(if ($j.jar) { $j.jar } else { $p.jar })
        javaVersion        = $(if ($j.javaVersion) { $j.javaVersion } else { $p.javaVersion })
        type               = $j.type
    }
}
