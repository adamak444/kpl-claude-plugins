# Hook SessionStart: vynuti setup a vlozi do kontextu 1-2 radky (setrne na tokeny, bez sitovych volani).
. "$PSScriptRoot\common.ps1"
$in = Read-HookInput
$source = 'startup'
if ($in -and $in.source) { $source = $in.source }

Install-Launcher

if (-not (Test-SetupDone)) {
    Write-Output '[KPL kontext] Tento pocitac jeste neni pripojen ke sdilenemu kontextu projektu (Forgejo). DRIVE nez zacnes resit pozadavek uzivatele, jednou vetou mu to oznam a spust skill kpl:setup (jednorazove prihlaseni firemnim Microsoft uctem v prohlizeci).'
    exit 0
}

$me = Read-Json $UserPath
if ($source -eq 'startup' -or $source -eq 'clear') {
    Set-State @{ activeProject = $null; loadedAt = $null; lastReminder = $null }
}
$local = (Get-LocalProjectIds | Select-Object -Last 30) -join ', '
if (-not $local) { $local = '(zatim zadne)' }
Write-Output "[KPL kontext] Uzivatel @$($me.login), obory: $(@($me.obory) -join ', '). Kazdy projekt (zakazka, cislo) ma sdileny kontext v repu na Forgeji; lokalne stazene: $local. Kdyz uzivatel chce pokracovat/navazat na projekt nebo se pta, co kdo na projektu udelal, pouzij skill kpl:load <cislo>. Ulozeni/predani prace = skill kpl:save."

$s = Get-State
if ($s.activeProject -and ($source -eq 'compact' -or $source -eq 'resume')) {
    Write-Output "[KPL kontext] Aktivni projekt v teto session: $($s.activeProject). Po kompaktaci si v pripade potreby znovu nacti stav (kpl:load $($s.activeProject))."
}
exit 0
