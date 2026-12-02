# KPL kontext - instalace pluginu do Claude Code (terminal i zalozka Code v Claude Desktop).
# Nic neinstaluje do systemu a nepotrebuje admin prava: jen prida marketplace + plugin do
# uzivatelskeho nastaveni Claude (%USERPROFILE%\.claude\settings.json, zaloha *.bak-kpl).
# Claude si plugin stahne sam pri dalsim spusteni.
#
#   Instalace (PowerShell):
#     irm https://raw.githubusercontent.com/adamak444/kpl-claude-plugins/main/install.ps1 | iex
#   Odinstalace:
#     & ([scriptblock]::Create((irm https://raw.githubusercontent.com/adamak444/kpl-claude-plugins/main/install.ps1))) -Uninstall
#
# Pozn.: zamerne jen ASCII a bez 'exit' (pri spusteni pres iex by zavrel okno PowerShellu).
param([switch]$Uninstall)

& {
    param([bool]$Uninstall)
    $ErrorActionPreference = 'Stop'
    $Repo = 'adamak444/kpl-claude-plugins'
    $Marketplace = 'kpl'
    $Plugin = 'kpl@kpl'
    $dir = if ($env:KPL_CLAUDE_DIR) { $env:KPL_CLAUDE_DIR } else { Join-Path $env:USERPROFILE '.claude' }
    $file = Join-Path $dir 'settings.json'
    $utf8 = New-Object System.Text.UTF8Encoding($false)

    if (-not $Uninstall -and -not (Get-Command git -ErrorAction SilentlyContinue)) {
        Write-Host 'CHYBI Git for Windows - plugin ho potrebuje (prihlaseni k Forgeji a ukladani kontextu).' -ForegroundColor Yellow
        Write-Host 'Stahnete ho z https://git-scm.com/download/win (pri instalaci "jen pro me" nejsou potreba admin prava),'
        Write-Host 'pak tento prikaz spustte znovu. Nic nebylo zmeneno.'
        return
    }

    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    $json = $null; $backup = $false
    if (Test-Path -LiteralPath $file) {
        $raw = [IO.File]::ReadAllText($file, $utf8)
        if ($raw.Trim()) {
            try { $json = $raw | ConvertFrom-Json }
            catch { Write-Host "CHYBA: $file neni platny JSON - nic nemenim. Opravte ho nebo ho prejmenujte a spustte znovu." -ForegroundColor Red; return }
        }
        Copy-Item -LiteralPath $file -Destination "$file.bak-kpl" -Force; $backup = $true
    }
    if ($null -eq $json) { $json = New-Object psobject }

    foreach ($name in @('extraKnownMarketplaces', 'enabledPlugins')) {
        if (-not $json.PSObject.Properties[$name] -or $null -eq $json.$name) {
            $json | Add-Member -NotePropertyName $name -NotePropertyValue (New-Object psobject) -Force
        }
    }

    if ($Uninstall) {
        $json.extraKnownMarketplaces.PSObject.Properties.Remove($Marketplace)
        $json.enabledPlugins.PSObject.Properties.Remove($Plugin)
    } else {
        $src = [pscustomobject]@{ source = [pscustomobject]@{ source = 'github'; repo = $Repo }; autoUpdate = $true }
        $json.extraKnownMarketplaces | Add-Member -NotePropertyName $Marketplace -NotePropertyValue $src -Force
        $json.enabledPlugins | Add-Member -NotePropertyName $Plugin -NotePropertyValue $true -Force
    }

    [IO.File]::WriteAllText($file, ($json | ConvertTo-Json -Depth 50), $utf8)

    if ($Uninstall) {
        Write-Host 'KPL kontext odebran z nastaveni Claude. Projevi se po restartu Claude.' -ForegroundColor Green
        Write-Host "Mistni data (stazene kontexty projektu) zustala v $env:USERPROFILE\.kpl-kontext - muzete je smazat."
    } else {
        Write-Host 'Hotovo - KPL kontext je pridany do nastaveni Claude.' -ForegroundColor Green
        Write-Host '1. Zavrete a znovu otevrete Claude (Desktop: zalozka Code, lokalni session; nebo prikaz claude v terminalu).'
        Write-Host '2. Plugin se pri startu stahne sam. Kdyz se Claude v nove session hned nezepta na vas obor, restartujte ho jeste jednou.'
        Write-Host '3. Pri prvnim pouziti se otevre prohlizec: Prihlasit pres Microsoft -> Povolit.'
        if ($backup) { Write-Host "(Zaloha puvodniho nastaveni: $file.bak-kpl)" }
    }
} $Uninstall.IsPresent
