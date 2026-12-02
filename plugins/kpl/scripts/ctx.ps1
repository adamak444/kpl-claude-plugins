# KPL kontext - prace se sdilenym kontextem projektu (jedno Forgejo repo na projekt, slozky oboru).
#   ctx.ps1 list                               prehled projektu s kontextem
#   ctx.ps1 load <projekt>                     README + stav oboru + nove zaznamy od meho posledniho ulozeni
#   ctx.ps1 prepare <projekt> [-Obor X]        pull + cesty pro zapis + aktualni context.md oboru (pred ulozenim)
#   ctx.ps1 create <projekt> -Title "..."      zalozi repo projektu ze sablony (jen po potvrzeni uzivatelem)
#   ctx.ps1 commit <projekt> -Message "..."    kontrola limitu/tajnosti/konfliktu, commit, push (s retry)
#   ctx.ps1 continue <projekt>                 po vyreseni konfliktu dokonci rebase a push
#   ctx.ps1 status
# Pozn.: soubor je zamerne jen ASCII (PowerShell 5.1 cte .ps1 bez BOM jako ANSI).
param(
    [Parameter(Position = 0)][string]$Cmd = 'help',
    [Parameter(Position = 1)][string]$Project,
    [string]$Message,
    [string]$Obor,
    [string]$Title
)
. "$PSScriptRoot\common.ps1"

$EmptyMarker = '<!-- prazdne'

function Stop-With([string]$Code, [string]$Msg, [int]$Exit = 2) { Write-Output "$Code : $Msg"; exit $Exit }

function Assert-Setup {
    if (-not (Test-SetupDone)) { Stop-With 'ERROR NOT_SETUP' 'Kontext neni nastaven - spust skill kpl:setup.' }
}

function Use-Project {
    if (-not $Project) { Stop-With 'ERROR NO_PROJECT' 'Chybi cislo projektu - zeptej se uzivatele.' }
    if ($Project -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$') { Stop-With 'ERROR BAD_PROJECT' "Neplatny identifikator projektu '$Project'." }
    $script:RepoDir = Get-ProjectPath $Project
}

function Test-LocalClone { return (Test-Path -LiteralPath (Join-Path $RepoDir '.git')) }

# Zajisti aktualni lokalni klon. Vraci 'ok' | 'missing' | 'offline'
function Sync-Project {
    if (Test-LocalClone) {
        $r = Invoke-Git @('pull', '--rebase', '--autostash', '--quiet')
        if ($r.Code -ne 0) { Write-Output "WARN: git pull selhal (pracuji s lokalni kopii): $($r.Err)" }
        return 'ok'
    }
    $exists = Test-RemoteRepo $Project
    if ($exists -eq $false) { return 'missing' }
    if ($null -eq $exists) { return 'offline' }
    New-Item -ItemType Directory -Force $ProjRoot | Out-Null
    $c = Invoke-Git @('clone', '--quiet', (Get-RepoUrl $Project), $RepoDir) -Dir $ProjRoot
    if ($c.Code -ne 0) { Stop-With 'ERROR CLONE' $c.Err }
    return 'ok'
}

function Get-Me { return (Read-Json $UserPath) }

function Read-Text([string]$Path) { return [IO.File]::ReadAllText($Path, $Utf8).TrimEnd() }

function Show-File([string]$Path, [string]$Label) {
    if (Test-Path -LiteralPath $Path) { Write-Output "===== $Label ====="; Write-Output (Read-Text $Path) }
}

# Vybere sekce "## Souhrn..." a "## Pro ostatni..." (to, co ostatni obory potrebuji vedet).
function Get-SharedSections([string]$Text) {
    $out = New-Object System.Collections.Generic.List[string]
    $take = $false
    foreach ($line in ($Text -split "`r?`n")) {
        if ($line -match '^## ') { $take = ($line -match '^## (Souhrn|Pro ostatn)') }
        if ($take -and $line.Trim() -and $line.Trim() -ne '-') { $out.Add($line) }
    }
    return ($out -join "`n")
}

function Resolve-Obor([object]$Me, [switch]$Required) {
    if ($Obor) {
        $m = @($Cfg.obory | Where-Object { $_ -eq $Obor -or $_ -like "*_$Obor" -or $_ -like "$Obor`_*" })
        if ($m.Count -ne 1) { Stop-With 'ERROR BAD_OBOR' "Neznamy obor '$Obor'. Moznosti: $($Cfg.obory -join ', ')" }
        return $m[0]
    }
    $mine = @($Me.obory)
    if ($mine.Count -eq 1) { return $mine[0] }
    if ($Required) {
        $opts = $Cfg.obory; if ($mine.Count -gt 1) { $opts = $mine }
        Stop-With 'OBOR_NEEDED' "Za jaky obor ukladas? Zeptej se / odvod z konverzace a spust znovu s -Obor <obor>. Moznosti: $($opts -join ', ')" 3
    }
    return $null
}

function Get-LineCount([string]$Path) { return ((Read-Text $Path) -split "`n").Count }

function Get-ConflictMarkedFiles {
    $files = @(Get-ChildItem -LiteralPath $RepoDir -Recurse -File -Filter '*.md' -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '\\\.git\\' })
    return @($files | Where-Object { [IO.File]::ReadAllText($_.FullName, $Utf8) -match '(?m)^(<{7} |={7}\r?$|>{7} )' } | ForEach-Object { $_.FullName })
}

function Push-WithRetry {
    for ($i = 1; $i -le 3; $i++) {
        $p = Invoke-Git @('push', '--quiet', '-u', 'origin', 'HEAD')
        if ($p.Code -eq 0) { return }
        $r = Invoke-Git @('pull', '--rebase', '--quiet')
        if ($r.Code -ne 0) {
            $conf = (Invoke-Git @('diff', '--name-only', '--diff-filter=U')).Out
            if ($conf) {
                Write-Output "CONFLICT : kolega mezitim zmenil stejne soubory. Otevri je, sluc obe verze (zachovej obsah obou, odstran znacky <<<<<<< ======= >>>>>>>), pak spust: ctx.ps1 continue $Project"
                $conf -split "`n" | ForEach-Object { Write-Output ("  " + (Join-Path $RepoDir $_.Trim())) }
                exit 4
            }
            Write-Output "WARN: pull selhal: $($r.Err)"
        }
    }
    Stop-With 'ERROR PUSH' 'Push se nepovedl ani na 3. pokus (sit/opravneni?). Zmeny jsou commitnute lokalne, odeslou se pri pristim ulozeni.' 5
}

function Write-CommitMessage([string]$Text) {
    $f = Join-Path $KHome 'commit-msg.txt'
    [IO.File]::WriteAllText($f, $Text, $Utf8)
    $c = Invoke-Git @('commit', '--quiet', '-F', $f)
    [IO.File]::Delete($f)
    return $c
}

function Expand-Template([string]$Name, [hashtable]$Vars) {
    $t = [IO.File]::ReadAllText((Join-Path $PluginRoot "templates\$Name"), $Utf8)
    foreach ($k in $Vars.Keys) { $t = $t.Replace("{{$k}}", [string]$Vars[$k]) }
    return $t
}

switch ($Cmd) {

    'list' {
        Assert-Setup
        $remote = Get-RemoteProjectIds
        $local = Get-LocalProjectIds
        if ($null -eq $remote) { Write-Output 'WARN: Forgejo nedostupne - jen lokalni kopie:'; $remote = $local }
        foreach ($id in (@($remote) + @($local) | Sort-Object -Unique)) {
            $title = ''
            $rf = Join-Path (Get-ProjectPath $id) 'README.md'
            if (Test-Path -LiteralPath $rf) { $title = ' | ' + (([IO.File]::ReadAllLines($rf, $Utf8) | Select-Object -First 1) -replace '^#\s*', '') }
            Write-Output "$id$title"
        }
    }

    'load' {
        Assert-Setup; Use-Project
        $s = Sync-Project
        if ($s -eq 'missing') { Stop-With 'NOT_FOUND' "Projekt $Project zatim nema kontext (repo se zalozi pri prvnim /kpl:save)." 3 }
        if ($s -eq 'offline') { Stop-With 'ERROR OFFLINE' 'Forgejo neni dostupne nebo vyprselo prihlaseni a projekt neni stazeny lokalne.' }
        $me = Get-Me
        $mine = @($me.obory)
        Write-Output "KDO_JSEM: @$($me.login) (obory: $($mine -join ', '))"
        Show-File (Join-Path $RepoDir 'README.md') "README $Project"

        foreach ($o in $Cfg.obory) {
            $cf = Join-Path $RepoDir "$o\context.md"
            if (-not (Test-Path -LiteralPath $cf)) { continue }
            $txt = Read-Text $cf
            if ($txt.Contains($EmptyMarker)) { continue }
            if ($mine -contains $o) { Write-Output "===== $o/context.md (tvuj obor - cely) ====="; Write-Output $txt }
            else {
                $sh = Get-SharedSections $txt
                if ($sh) { Write-Output "===== $o (souhrn + pro ostatni) ====="; Write-Output $sh }
            }
        }

        $logs = @(Get-ChildItem -LiteralPath $RepoDir -Recurse -File -Filter '*.md' | Where-Object { $_.Directory.Name -eq 'log' } | Sort-Object Name)
        $mineIdx = -1
        for ($i = 0; $i -lt $logs.Count; $i++) { if ($logs[$i].BaseName -like "*_$($me.login)") { $mineIdx = $i } }
        $since = @($logs | Select-Object -Skip ($mineIdx + 1))
        $max = [int]$Cfg.loadMaxLogs
        $skipped = 0
        if ($since.Count -gt 0) {
            $label = 'NOVE od tveho posledniho ulozeni'
            if ($mineIdx -lt 0) { $label = 'POSLEDNI zaznamy (zatim jsi do projektu nic neulozil)' }
            $show = @($since | Select-Object -Last $max)
            $skipped = $since.Count - $show.Count
        } else {
            $label = 'NIC NOVEHO od tveho posledniho ulozeni; pro orientaci posledni zaznam'
            $show = @($logs | Select-Object -Last 1)
        }
        if ($logs.Count -gt 0) {
            Write-Output "===== LOG: $label ====="
            foreach ($f in $show) { Show-File $f.FullName "$($f.Directory.Parent.Name)/log/$($f.Name)" }
            if ($skipped -gt 0) { Write-Output "(dalsich $skipped novych zaznamu vynechano - cti je jen kdyz je to potreba: $RepoDir\<obor>\log)" }
        }
        Write-Output "(zaznamu celkem: $($logs.Count) | web: $(Get-RepoWebUrl $Project))"
        Set-State @{ activeProject = $Project; loadedAt = (Get-NowIso); lastReminder = $null }
    }

    'prepare' {
        Assert-Setup; Use-Project
        $s = Sync-Project
        if ($s -eq 'missing') { Stop-With 'REPO_MISSING' "Projekt $Project jeste nema repo. Over u uzivatele cislo projektu a zeptej se na nazev zakazky, pak: ctx.ps1 create $Project -Title `"<nazev>`"" 3 }
        if ($s -eq 'offline') { Stop-With 'ERROR OFFLINE' 'Forgejo neni dostupne nebo vyprselo prihlaseni.' }
        $me = Get-Me
        $o = Resolve-Obor $me -Required
        $ts = Get-Date -Format 'yyyy-MM-dd_HHmmss'
        Write-Output "KDO_JSEM: @$($me.login) | OBOR: $o"
        Write-Output "LOG_PATH=$(Join-Path $RepoDir "$o\log\$($ts)_$($me.login).md")"
        Write-Output "CONTEXT_PATH=$(Join-Path $RepoDir "$o\context.md")"
        Write-Output "README_PATH=$(Join-Path $RepoDir 'README.md')"
        Write-Output "LOG_TEMPLATE=$(Join-Path $PluginRoot 'templates\LOG.md')"
        Write-Output "LIMITY (radky): README<=$($Cfg.limits.readme) context<=$($Cfg.limits.context) log<=$($Cfg.limits.log)"
        $cf = Join-Path $RepoDir "$o\context.md"
        if (Test-Path -LiteralPath $cf) {
            $txt = Read-Text $cf
            if ($txt.Contains($EmptyMarker)) { Write-Output "===== $o/context.md je PRAZDNA SABLONA - vypln ji (radek '$EmptyMarker ...' smaz) =====" }
            else { Write-Output "===== $o/context.md (aktualni z repa - sluc s nim, neprepisuj veci ostatnich) =====" }
            Write-Output $txt
        }
    }

    'create' {
        Assert-Setup; Use-Project
        if (-not $Title) { Stop-With 'ERROR NO_TITLE' 'Chybi -Title (nazev zakazky) - zeptej se uzivatele.' }
        $exists = Test-RemoteRepo $Project
        if ($exists -eq $true) { Stop-With 'EXISTS' "Repo projektu $Project uz existuje - pouzij prepare/load." 3 }
        if ($null -eq $exists) { Stop-With 'ERROR OFFLINE' 'Forgejo neni dostupne nebo vyprselo prihlaseni.' }
        $r = New-RemoteRepo $Project $Title
        if (-not $r.Ok) {
            if ($r.Status -eq 403) { Stop-With 'ERROR FORBIDDEN' "Nemas pravo zakladat repa v organizaci $Org (admin: tymu zapnout 'Vytvaret repozitare')." }
            Stop-With 'ERROR CREATE' "$($r.Status) $($r.Data)"
        }
        $me = Get-Me
        $vars = @{ ID = $Project; TITLE = $Title; LOGIN = $me.login; DATE = (Get-Date -Format 'yyyy-MM-dd') }
        if (Test-Path -LiteralPath $RepoDir) { Stop-With 'ERROR LOCAL_EXISTS' "Lokalni slozka $RepoDir uz existuje - presun ji stranou." }
        New-Item -ItemType Directory -Force $RepoDir | Out-Null
        [IO.File]::WriteAllText((Join-Path $RepoDir 'README.md'), (Expand-Template 'project\README.md' $vars), $Utf8)
        [IO.File]::WriteAllText((Join-Path $RepoDir '.gitignore'), (Expand-Template 'project\gitignore.txt' $vars), $Utf8)
        [IO.File]::WriteAllText((Join-Path $RepoDir '.gitattributes'), (Expand-Template 'project\gitattributes.txt' $vars), $Utf8)
        foreach ($o in $Cfg.obory) {
            New-Item -ItemType Directory -Force (Join-Path $RepoDir "$o\log") | Out-Null
            $vars.OBOR = $o
            [IO.File]::WriteAllText((Join-Path $RepoDir "$o\context.md"), (Expand-Template 'context.md' $vars), $Utf8)
            [IO.File]::WriteAllText((Join-Path $RepoDir "$o\log\.gitkeep"), '', $Utf8)
        }
        Invoke-Git @('init', '--quiet', '-b', 'main') | Out-Null
        Invoke-Git @('add', '-A') | Out-Null
        Write-CommitMessage "${Project}: zalozeni kontextu ($Title)" | Out-Null
        Invoke-Git @('remote', 'add', 'origin', (Get-RepoUrl $Project)) | Out-Null
        $p = Invoke-Git @('push', '--quiet', '-u', 'origin', 'main')
        if ($p.Code -ne 0) { Stop-With 'ERROR PUSH' $p.Err 5 }
        Write-Output "OK: zalozeno repo $(Get-RepoWebUrl $Project) (slozky: $($Cfg.obory -join ', ')). Pokracuj: ctx.ps1 prepare $Project"
    }

    'commit' {
        Assert-Setup; Use-Project
        if (-not (Test-LocalClone)) { Stop-With 'ERROR NO_CLONE' "Projekt $Project neni stazeny - nejdriv prepare." }
        if (-not $Message) { $Message = "${Project}: aktualizace kontextu" }
        $marked = Get-ConflictMarkedFiles
        if ($marked.Count -gt 0) { Stop-With 'CONFLICT' ("Soubory obsahuji znacky konfliktu, nejdriv je sluc: " + ($marked -join ', ')) 4 }
        # Do kontextu patri jen Markdown (vykresy, modely a data zustavaji na sitovem disku).
        Invoke-Git @('add', '-A', '--', '*.md') | Out-Null
        $files = @((Invoke-Git @('diff', '--cached', '--name-only')).Out -split "`n" | Where-Object { $_ })
        if ($files.Count -eq 0) { Stop-With 'NOTHING' 'Zadne zmeny k ulozeni.' 0 }

        $over = @()
        foreach ($f in $files) {
            $full = Join-Path $RepoDir $f
            if (-not (Test-Path -LiteralPath $full)) { continue }
            $lim = $null
            if ($f -eq 'README.md') { $lim = [int]$Cfg.limits.readme }
            elseif ($f -like '*/context.md') { $lim = [int]$Cfg.limits.context }
            elseif ($f -like '*/log/*.md') { $lim = [int]$Cfg.limits.log }
            if ($lim) { $n = Get-LineCount $full; if ($n -gt $lim) { $over += "$f ($n > $lim)" } }
        }
        if ($over.Count -gt 0) {
            Invoke-Git @('reset', '-q') | Out-Null
            Stop-With 'LIMIT' ("Prilis dlouhe, zkrat a spust commit znovu: " + ($over -join '; ')) 6
        }

        $diff = (Invoke-Git @('diff', '--cached', '-U0')).Out -split "`n" | Where-Object { $_ -like '+*' -and $_ -notlike '+++*' }
        $secretRx = '(?i)(heslo|password|passwd|pwd|token|api[_-]?key|secret|private[_-]?key)\s*[:=]\s*\S{6,}|-----BEGIN [A-Z ]*PRIVATE KEY-----|\bgh[pousr]_[A-Za-z0-9]{20,}'
        $hits = @($diff | Where-Object { $_ -match $secretRx })
        if ($hits.Count -gt 0) {
            Invoke-Git @('reset', '-q') | Out-Null
            Stop-With 'SECRET' ("Zapis obsahuje neco jako heslo/token - odstran to (napis jen 'heslo je v trezoru X') a spust commit znovu. Radku: " + $hits.Count) 7
        }

        $c = Write-CommitMessage $Message
        if ($c.Code -ne 0) { Stop-With 'ERROR COMMIT' $c.Err }
        Push-WithRetry
        Set-State @{ lastSave = (Get-NowIso); activeProject = $Project; lastReminder = $null }
        $sha = (Invoke-Git @('rev-parse', '--short', 'HEAD')).Out
        Write-Output "OK: ulozeno a odeslano ($sha): $($files -join ', ') | $(Get-RepoWebUrl $Project)"
    }

    'continue' {
        Assert-Setup; Use-Project
        $marked = Get-ConflictMarkedFiles
        if ($marked.Count -gt 0) { Stop-With 'CONFLICT' ("Stale obsahuji znacky konfliktu: " + ($marked -join ', ')) 4 }
        Invoke-Git @('add', '-A', '--', '*.md') | Out-Null
        $gitDir = Join-Path $RepoDir '.git'
        if ((Test-Path -LiteralPath (Join-Path $gitDir 'rebase-merge')) -or (Test-Path -LiteralPath (Join-Path $gitDir 'rebase-apply'))) {
            $r = Invoke-Git @('-c', 'core.editor=true', 'rebase', '--continue')
            if ($r.Code -ne 0) { Stop-With 'ERROR REBASE' ($r.Out + ' ' + $r.Err) }
        } elseif ((Invoke-Git @('diff', '--cached', '--name-only')).Out) {
            Write-CommitMessage "${Project}: slouceni po konfliktu" | Out-Null
        }
        Push-WithRetry
        Set-State @{ lastSave = (Get-NowIso); lastReminder = $null }
        Write-Output 'OK: konflikt vyresen, odeslano.'
    }

    'status' {
        $me = Get-Me
        $s = Get-State
        Write-Output "setup: $(Test-SetupDone) | uzivatel: @$($me.login) | obory: $(@($me.obory) -join ', ') | data: $ProjRoot"
        Write-Output "aktivni projekt: $($s.activeProject) | nacteno: $($s.loadedAt) | posledni ulozeni: $($s.lastSave)"
        Write-Output "lokalne stazene projekty: $((Get-LocalProjectIds) -join ', ')"
    }

    default {
        Write-Output 'Pouziti: ctx.ps1 list | load <p> | prepare <p> [-Obor X] | create <p> -Title "..." | commit <p> -Message "..." | continue <p> | status'
    }
}
