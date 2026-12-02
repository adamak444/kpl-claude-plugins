# Hook Stop: kdyz je aktivni projekt a od posledniho ulozeni/nacteni ubehlo vic nez reminderMinutes,
# jednou zablokuje ukonceni tahu a da Claudovi pokyn nabidnout (ask) nebo rovnou provest (auto) ulozeni.
. "$PSScriptRoot\common.ps1"
$in = Read-HookInput
if ($in -and $in.stop_hook_active) { exit 0 }
if (-not (Test-SetupDone)) { exit 0 }

$s = Get-State
if (-not $s.activeProject) { exit 0 }

$ref = $null
foreach ($v in @($s.lastSave, $s.lastReminder, $s.loadedAt)) {
    if ($v) { $t = [datetime]::Parse($v); if (-not $ref -or $t -gt $ref) { $ref = $t } }
}
if (-not $ref) { exit 0 }
$mins = [int]((Get-Date) - $ref).TotalMinutes
if ($mins -lt [int]$Cfg.reminderMinutes) { exit 0 }

Set-State @{ lastReminder = (Get-NowIso) }
$p = $s.activeProject
if ($Cfg.reminderMode -eq 'auto') {
    $reason = "[KPL kontext] Od posledniho ulozeni kontextu projektu $p ubehlo $mins min. Pokud se od te doby na projektu udelalo neco podstatneho, spust skill kpl:save v rezimu auto (bez otazek, kratky zapis) a pak jednou vetou oznam, ze je ulozeno. Pokud ne, nedelej nic."
} else {
    $reason = "[KPL kontext] Od posledniho ulozeni kontextu projektu $p ubehlo $mins min. Pokud se od te doby na projektu udelalo neco, co by mel vedet kolega, pridej na konec odpovedi jednu kratkou vetu s nabidkou ulozeni (/kpl:save). Jinak nedelej nic."
}
[ordered]@{ decision = 'block'; reason = $reason } | ConvertTo-Json -Compress
exit 0
