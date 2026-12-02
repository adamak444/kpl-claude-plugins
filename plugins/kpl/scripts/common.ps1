# Spolecne funkce pro KPL kontext (Forgejo, jedno repo na projekt). Kompatibilni s Windows PowerShell 5.1.
# Pozn.: soubor je zamerne jen ASCII (PowerShell 5.1 cte .ps1 bez BOM jako ANSI).
$ErrorActionPreference = 'Continue'
$script:Utf8 = New-Object System.Text.UTF8Encoding($false)
[Console]::OutputEncoding = $script:Utf8
$OutputEncoding = $script:Utf8

$script:PluginRoot = Split-Path -Parent $PSScriptRoot
$script:Cfg = [IO.File]::ReadAllText((Join-Path $script:PluginRoot 'config.json'), $script:Utf8) | ConvertFrom-Json

# Lokalni data (mimo plugin, aby prezila update pluginu). KPL_KONTEXT_HOME = override pro testy.
if ($env:KPL_KONTEXT_HOME) { $script:KHome = $env:KPL_KONTEXT_HOME }
else { $script:KHome = Join-Path $env:USERPROFILE '.kpl-kontext' }
$script:ProjRoot  = Join-Path $script:KHome 'projects'
$script:StatePath = Join-Path $script:KHome 'state.json'
$script:UserPath  = Join-Path $script:KHome 'user.json'
$script:RepoDir   = $script:KHome   # prepise se na adresar projektu (Use-Project v ctx.ps1)
$script:BaseUrl   = $script:Cfg.forgejoUrl.TrimEnd('/')
$script:Org       = $script:Cfg.org
$script:TestMode  = [bool]$script:Cfg.testRemoteDir
$script:AuthHeader = $null

function Read-Json([string]$Path) {
    if (Test-Path -LiteralPath $Path) { return ([IO.File]::ReadAllText($Path, $script:Utf8) | ConvertFrom-Json) }
    return $null
}

function Write-Json([string]$Path, $Obj) {
    [IO.File]::WriteAllText($Path, ($Obj | ConvertTo-Json -Depth 6), $script:Utf8)
}

function Get-State {
    $s = Read-Json $script:StatePath
    if (-not $s) { $s = New-Object psobject }
    return $s
}

function Set-State([hashtable]$Values) {
    if (-not (Test-Path -LiteralPath $script:KHome)) { New-Item -ItemType Directory -Force $script:KHome | Out-Null }
    $s = Get-State
    foreach ($k in $Values.Keys) { $s | Add-Member -NotePropertyName $k -NotePropertyValue $Values[$k] -Force }
    Write-Json $script:StatePath $s
}

function Get-NowIso { return (Get-Date).ToString('s') }

function Read-HookInput {
    try {
        $raw = [Console]::In.ReadToEnd()
        if ($raw) { return ($raw | ConvertFrom-Json) }
    } catch { }
    return $null
}

# Spusti git s UTF-8 vystupem; vraci Code/Out/Err. Nepouziva PowerShell presmerovani (5.1 ho kazi).
function Invoke-Git {
    param([string[]]$GitArgs, [string]$Dir = $script:RepoDir, [string]$StdIn)
    $quoted = foreach ($a in $GitArgs) {
        if ($a -eq '') { '""' }
        elseif ($a -match '[\s"]') { '"' + ($a -replace '"', '\"') + '"' }
        else { $a }
    }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'git'
    $psi.Arguments = '-c core.quotepath=off ' + ($quoted -join ' ')
    $psi.WorkingDirectory = $Dir
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardInput = $true
    $psi.StandardOutputEncoding = $script:Utf8
    $psi.StandardErrorEncoding = $script:Utf8
    # Vstup procesu se koduje podle [Console]::InputEncoding; v UTF-8 konzoli (napr. Claude Desktop)
    # by .NET poslal na zacatek BOM a git credential by vstup odmitl ("missing protocol field").
    $prevIn = $null
    try { $prevIn = [Console]::InputEncoding; [Console]::InputEncoding = $script:Utf8 } catch { $prevIn = $null }
    try { $p = [System.Diagnostics.Process]::Start($psi) }
    finally { if ($prevIn) { try { [Console]::InputEncoding = $prevIn } catch { } } }
    if ($StdIn) {
        $bytes = $script:Utf8.GetBytes($StdIn)
        $p.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
        $p.StandardInput.BaseStream.Flush()
    }
    $p.StandardInput.BaseStream.Close()
    $errTask = $p.StandardError.ReadToEndAsync()
    $out = $p.StandardOutput.ReadToEnd()
    $p.WaitForExit()
    return [pscustomobject]@{ Code = $p.ExitCode; Out = $out.TrimEnd(); Err = $errTask.Result.TrimEnd() }
}

function Test-SetupDone { return (Test-Path -LiteralPath $script:UserPath) }

# --- Forgejo API: token bere z Git Credential Manageru (ten pri potrebe otevre prohlizec). Token se nevypisuje. ---
function Get-AuthHeader([switch]$Renew) {
    $credIn = "protocol=https`nhost=$(([Uri]$script:BaseUrl).Authority)`n`n"
    if ($Renew -and $script:CredOut) { Invoke-Git @('credential', 'reject') -Dir $script:KHome -StdIn ($script:CredOut + "`n`n") | Out-Null; $script:AuthHeader = $null }
    if ($script:AuthHeader) { return $script:AuthHeader }
    $fill = Invoke-Git @('credential', 'fill') -Dir $script:KHome -StdIn $credIn
    $tok = ($fill.Out -split "`n" | Where-Object { $_ -like 'password=*' } | Select-Object -First 1)
    if (-not $tok) { $script:LastAuthErr = ($fill.Err -split "`n" | Where-Object { $_ -notmatch '^\s+at ' } | Select-Object -First 3) -join ' | '; return $null }
    $script:CredOut = $fill.Out
    $script:AuthHeader = 'Bearer ' + $tok.Substring(9).Trim()
    return $script:AuthHeader
}

# Vraci @{ Ok; Status; Data }. Pri 401 jednou obnovi token (GCM: refresh token nebo prohlizec).
function Invoke-Forgejo([string]$Method, [string]$Path, $Body) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    for ($attempt = 1; $attempt -le 2; $attempt++) {
        $h = Get-AuthHeader -Renew:($attempt -eq 2)
        if (-not $h) { return [pscustomobject]@{ Ok = $false; Status = 0; Data = "prihlaseni se nedokoncilo (git: $($script:LastAuthErr))" } }
        $params = @{ Uri = "$($script:BaseUrl)/api/v1$Path"; Method = $Method; Headers = @{ Authorization = $h }; TimeoutSec = 30 }
        if ($null -ne $Body) {
            $params.Body = $script:Utf8.GetBytes(($Body | ConvertTo-Json -Depth 5 -Compress))
            $params.ContentType = 'application/json; charset=utf-8'
        }
        try {
            $data = Invoke-RestMethod @params
            Invoke-Git @('credential', 'approve') -Dir $script:KHome -StdIn ($script:CredOut + "`n`n") | Out-Null
            return [pscustomobject]@{ Ok = $true; Status = 200; Data = $data }
        } catch {
            $status = 0
            if ($_.Exception.Response) { $status = [int]$_.Exception.Response.StatusCode }
            if ($status -ne 401) { return [pscustomobject]@{ Ok = $false; Status = $status; Data = $_.Exception.Message } }
        }
    }
    return [pscustomobject]@{ Ok = $false; Status = 401; Data = 'token odmitnut' }
}

# --- Projekty: jedno repo na projekt v organizaci Cfg.org ---
function Get-RepoName([string]$Id) { return "$($script:Cfg.repoPrefix)$Id" }
function Get-ProjectPath([string]$Id) { return (Join-Path $script:ProjRoot $Id) }

function Get-RepoUrl([string]$Id) {
    if ($script:TestMode) { return ((Join-Path $script:Cfg.testRemoteDir ((Get-RepoName $Id) + '.git')) -replace '\\', '/') }
    return "$($script:BaseUrl)/$($script:Org)/$(Get-RepoName $Id).git"
}

function Get-RepoWebUrl([string]$Id) {
    if ($script:TestMode) { return (Get-RepoUrl $Id) }
    return "$($script:BaseUrl)/$($script:Org)/$(Get-RepoName $Id)"
}

# $true = existuje, $false = neexistuje, $null = nelze zjistit (sit/prihlaseni)
function Test-RemoteRepo([string]$Id) {
    if ($script:TestMode) { return (Test-Path -LiteralPath (Join-Path $script:Cfg.testRemoteDir ((Get-RepoName $Id) + '.git'))) }
    $r = Invoke-Forgejo 'GET' "/repos/$($script:Org)/$(Get-RepoName $Id)"
    if ($r.Ok) { return $true }
    if ($r.Status -eq 404) { return $false }
    return $null
}

function New-RemoteRepo([string]$Id, [string]$Title) {
    if ($script:TestMode) {
        $bare = Join-Path $script:Cfg.testRemoteDir ((Get-RepoName $Id) + '.git')
        $g = Invoke-Git @('init', '--quiet', '--bare', '-b', 'main', $bare) -Dir $script:KHome
        return [pscustomobject]@{ Ok = ($g.Code -eq 0); Status = 0; Data = $g.Err }
    }
    $body = [ordered]@{ name = (Get-RepoName $Id); description = "Kontext projektu $Id - $Title"; private = $true; default_branch = 'main'; auto_init = $false }
    return (Invoke-Forgejo 'POST' "/orgs/$($script:Org)/repos" $body)
}

function Get-RemoteProjectIds {
    $prefix = $script:Cfg.repoPrefix
    $names = @()
    if ($script:TestMode) {
        $names = @(Get-ChildItem -LiteralPath $script:Cfg.testRemoteDir -Directory -Filter '*.git' -ErrorAction SilentlyContinue | ForEach-Object { $_.Name -replace '\.git$', '' })
    } else {
        for ($page = 1; $page -le 20; $page++) {
            $r = Invoke-Forgejo 'GET' "/orgs/$($script:Org)/repos?limit=50&page=$page"
            if (-not $r.Ok) { if ($page -eq 1) { return $null }; break }
            $batch = @($r.Data)
            $names += @($batch | ForEach-Object { $_.name })
            if ($batch.Count -lt 50) { break }
        }
    }
    return @($names | Where-Object { $_ -and $_.StartsWith($prefix) } | ForEach-Object { $_.Substring($prefix.Length) } | Sort-Object)
}

function Get-LocalProjectIds {
    if (-not (Test-Path -LiteralPath $script:ProjRoot)) { return @() }
    return @(Get-ChildItem -LiteralPath $script:ProjRoot -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName '.git') } | Sort-Object Name | ForEach-Object { $_.Name })
}

# Stabilni spoustece ~/.kpl-kontext/ctx.ps1 a setup.ps1 -> aktualni verze pluginu (skilly volaji tyto cesty).
function Install-Launcher {
    if (-not (Test-Path -LiteralPath $script:KHome)) { New-Item -ItemType Directory -Force $script:KHome | Out-Null }
    foreach ($n in @('ctx.ps1', 'setup.ps1')) {
        $target = Join-Path $PSScriptRoot $n
        $body = "# Generovano pluginem KPL kontext - neupravovat.`r`n& '$($target -replace "'", "''")' @args`r`nexit `$LASTEXITCODE`r`n"
        [IO.File]::WriteAllText((Join-Path $script:KHome $n), $body, $script:Utf8)
    }
}
