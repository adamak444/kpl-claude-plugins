---
name: setup
description: Jednorázově připojí tento počítač ke sdílenému kontextu projektů na firemním Forgeju (přihlášení firemním Microsoft účtem v prohlížeči, nastavení gitu, výběr oboru). Použij, když o to požádá hook KPL kontext, když jiný kpl skill hlásí NOT_SETUP/AUTH/ORG, když uživatel chce změnit svůj obor, nebo na /kpl:setup.
allowed-tools: Bash(powershell.exe *) PowerShell AskUserQuestion
---

# Připojení ke sdílenému kontextu

1. Řekni uživateli jednou větou: může se otevřít prohlížeč → na Forgeji **Přihlásit přes Microsoft** → **Povolit**. Heslo ani token nikam nevkládá.
2. Spusť (timeout 600000 ms, uživatel se přihlašuje):
   `powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$HOME/.kpl-kontext/setup.ps1"`
   (Při úplně prvním spuštění spouštěč ještě nemusí existovat – pak použij cestu ke `scripts/setup.ps1` v adresáři pluginu.)
3. Podle výstupu:
   - `OK` + `OBORY: …` → hotovo, oznam jednou větou a pokračuj původním požadavkem.
   - `OBOR_MISSING` → zeptej se (AskUserQuestion, multiSelect), ve kterém oboru uživatel pracuje: 01_MECH (mechanika/konstrukce), 02_SW (software/PLC), 03_SIM (simulace), 04_ELE (elektro), 05_3DP (3D tisk). Pak znovu setup s `-Obor "01_MECH,05_3DP"`.
   - `ERROR ORG` → přihlášení je OK, ale uživatel ještě není v organizaci: ať se ve webu Forgeja odhlásí a znovu přihlásí přes Microsoft (zařadí se automaticky), pak setup znovu.
   - `ERROR AUTH` → přihlášení se nedokončilo (zavřené okno, zrušeno); nabídni zopakování.
   - `ERROR NO_GIT` → je potřeba nainstalovat Git for Windows.
4. Nikdy nevypisuj ani neukládej token. Nic jiného než výše uvedené příkazy nespouštěj.
