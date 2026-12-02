# Jednorazove pripojeni k Forgeju: GCM OAuth (Microsoft ucet pres Forgejo) -> token ve Windows Credential Manageru,
# git identita z Forgejo API, kontrola pristupu do organizace, obory uzivatele. Idempotentni - jde spustit znovu.
# Pouziti: setup.ps1 [-Obor "01_MECH,05_3DP"]
# Pozn.: soubor je zamerne jen ASCII (PowerShell 5.1 cte .ps1 bez BOM jako ANSI).
param([string]$Obor)
. "$PSScriptRoot\common.ps1"

function Fail([string]$Code, [string]$Msg) { Write-Output "ERROR $Code : $Msg"; exit 2 }

if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Fail 'NO_GIT' 'Git for Windows neni nainstalovan (obsahuje i Git Credential Manager).' }
New-Item -ItemType Directory -Force $KHome | Out-Null
New-Item -ItemType Directory -Force $ProjRoot | Out-Null
Install-Launcher

$login = $null; $fullName = $null; $email = $null
if (-not $TestMode) {
    # --- 1) Git Credential Manager jen pro Forgejo host (globalni helper uzivatele nemenime) ---
    $k = "credential.$BaseUrl"
    Invoke-Git @('config', '--global', '--unset-all', "$k.helper") -Dir $KHome | Out-Null
    Invoke-Git @('config', '--global', '--add', "$k.helper", '') -Dir $KHome | Out-Null
    Invoke-Git @('config', '--global', '--add', "$k.helper", 'manager') -Dir $KHome | Out-Null
    $gcm = [ordered]@{
        'provider'               = 'generic'
        'oauthClientId'          = $Cfg.gcmClientId
        'oauthRedirectUri'       = 'http://127.0.0.1'
        'oauthAuthorizeEndpoint' = '/login/oauth/authorize'
        'oauthTokenEndpoint'     = '/login/oauth/access_token'
    }
    foreach ($name in $gcm.Keys) { Invoke-Git @('config', '--global', "$k.$name", $gcm[$name]) -Dir $KHome | Out-Null }

    # --- 2) Prihlaseni (prohlizec: Forgejo -> Prihlasit pres Microsoft -> Povolit) + identita ---
    Write-Output 'INFO: prihlaseni (muze se otevrit prohlizec / okno Git Credential Manager)...'
    $u = Invoke-Forgejo 'GET' '/user'
    if (-not $u.Ok) { Fail 'AUTH' "Prihlaseni se nepovedlo ($($u.Status)): $($u.Data)" }
    $login = $u.Data.login; $fullName = $u.Data.full_name; $email = $u.Data.email
    Write-Output "INFO: prihlasen jako $login ($fullName), token ulozen ve Windows Credential Manageru."

    # --- 3) Pristup do organizace s kontexty (clenstvi zaridi Forgejo samo pri prihlaseni pres Microsoft) ---
    $o = Invoke-Forgejo 'GET' "/user/orgs"
    $orgs = @(); if ($o.Ok) { $orgs = @($o.Data | ForEach-Object { $_.username }) }
    if ($orgs -notcontains $Org) {
        Fail 'ORG' "Uzivatel $login neni clenem organizace $Org (ma: [$($orgs -join ', ')]). Odhlasit se z Forgeja ve webu a znovu prihlasit pres Microsoft (tim se zaradi do tymu), pak setup znovu."
    }
} else {
    $login = (Invoke-Git @('config', '--global', 'user.name') -Dir $KHome).Out
    $email = (Invoke-Git @('config', '--global', 'user.email') -Dir $KHome).Out
    $fullName = $login
    if (-not $login) { Fail 'NO_IDENTITY' 'Chybi git config user.name.' }
    $login = ($login -replace '\s+', '').ToLower()
}
if (-not $fullName) { $fullName = $login }
if (-not $email) { $email = "$login@noreply.local" }

# Globalni git identitu nastavime jen pokud chybi (commity do kontextu ji pouzivaji).
if (-not (Invoke-Git @('config', '--global', 'user.name') -Dir $KHome).Out) { Invoke-Git @('config', '--global', 'user.name', $fullName) -Dir $KHome | Out-Null }
if (-not (Invoke-Git @('config', '--global', 'user.email') -Dir $KHome).Out) { Invoke-Git @('config', '--global', 'user.email', $email) -Dir $KHome | Out-Null }

# --- 4) Obory ---
$prev = Read-Json $UserPath
$obory = @()
if ($Obor) {
    foreach ($x in ($Obor -split '[,; ]+' | Where-Object { $_ })) {
        $m = @($Cfg.obory | Where-Object { $_ -eq $x -or $_ -like "*_$x" -or $_ -like "$x`_*" })
        if ($m.Count -ne 1) { Fail 'BAD_OBOR' "Neznamy obor '$x'. Moznosti: $($Cfg.obory -join ', ')" }
        $obory += $m[0]
    }
} elseif ($prev -and $prev.obory) { $obory = @($prev.obory) }

Write-Json $UserPath ([ordered]@{ login = $login; name = $fullName; email = $email; obory = $obory; setupAt = (Get-NowIso) })
Write-Output "OK: pripojeno jako $login ($fullName), organizace $Org, data: $ProjRoot"
if ($obory.Count -eq 0) { Write-Output "OBOR_MISSING: zeptej se, v jakem oboru/oborech uzivatel pracuje ($($Cfg.obory -join ', ')), a spust setup.ps1 -Obor <obory oddelene carkou>" }
else { Write-Output "OBORY: $($obory -join ', ')" }
