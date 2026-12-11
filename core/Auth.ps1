# Onyx Launcher - профиль игрока.
# Сейчас: локальный (offline) профиль - хватает для одиночной игры, модов и LAN.
# Вход через Microsoft (device code flow) - следующий этап, см. README.

function New-OnyxOfflineProfile {
    param([string]$Nickname)
    $md5 = [System.Security.Cryptography.MD5]::Create()
    try {
        $hash = $md5.ComputeHash([System.Text.Encoding]::UTF8.GetBytes('OfflinePlayer:' + $Nickname))
    } finally { $md5.Dispose() }
    $hash[6] = ($hash[6] -band 0x0F) -bor 0x30
    $hash[8] = ($hash[8] -band 0x3F) -bor 0x80
    $hex = ($hash | ForEach-Object { $_.ToString('x2') }) -join ''
    $uuid = '{0}-{1}-{2}-{3}-{4}' -f $hex.Substring(0,8), $hex.Substring(8,4), $hex.Substring(12,4), $hex.Substring(16,4), $hex.Substring(20,12)
    return [pscustomobject]@{
        name = $Nickname; uuid = $uuid; token = '0'; xuid = '0'; clientId = '0'; userType = 'legacy'; kind = 'offline'
    }
}

function Start-OnyxMicrosoftAuth {
    param($Config)
    throw 'Вход через Microsoft ещё не реализован. Используйте локальный профиль (offline).'
}
