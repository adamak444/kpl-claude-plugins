# Hook UserPromptSubmit: pri enforceSetup = "hard" nepusti zadny prompt, dokud neni hotovy setup (krome /kpl:setup).
. "$PSScriptRoot\common.ps1"
if ($Cfg.enforceSetup -ne 'hard') { exit 0 }
if (Test-SetupDone) { exit 0 }
$in = Read-HookInput
if ($in -and $in.prompt -match '^\s*/kpl:setup') { exit 0 }
[ordered]@{
    decision = 'block'
    reason   = 'Nejdriv je potreba jednorazove pripojit Claude ke sdilenemu kontextu projektu. Napis /kpl:setup (otevre se prohlizec, prihlas se firemnim Microsoft uctem).'
} | ConvertTo-Json -Compress
exit 0
