---
name: load
description: Načte sdílený kontext projektu/zakázky z firemního Forgeja – co kdo v jednotlivých oborech (MECH, SW, SIM, ELE, 3DP) udělal, stav a úkoly. Použij vždy, když uživatel chce pokračovat nebo navázat na práci na projektu identifikovaném číslem (např. „jdeme pokračovat s projektem 1017", „co udělal mechanik na 1017 a co mám dělat já", „jak je na tom 1020"), nebo na /kpl:load.
argument-hint: <číslo projektu>
allowed-tools: Bash(powershell.exe *) PowerShell
---

# Načtení kontextu projektu

Projekt: $ARGUMENTS — když chybí, vezmi číslo z požadavku uživatele; když ani tam není, spusť `… ctx.ps1 list` a zeptej se.

1. Spusť jediný příkaz (další soubory z repa nečti, výstup je už vybraný tak, aby šetřil tokeny):
   `powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$HOME/.kpl-kontext/ctx.ps1" load <číslo>`
   - `ERROR NOT_SETUP` → spusť skill kpl:setup a pak znovu.
   - `NOT_FOUND` → projekt zatím kontext nemá; založí se při prvním /kpl:save. Nabídni `list`, jestli nejde o překlep.
   - `ERROR OFFLINE` → Forgejo nedostupné / vypršelo přihlášení; nabídni kpl:setup.
2. Výstup obsahuje: README (karta projektu), celý `context.md` tvých oborů, u ostatních oborů jen souhrn a „pro ostatní“, a předávací záznamy od tvého posledního uložení (napříč obory).
3. Odpověz stručně (do ~10 řádků), z pohledu uživatele z řádku `KDO_JSEM`:
   - co je nového (kdo, jaký obor, co udělal, problémy),
   - jeho úkoly a to, co po jeho oboru chtějí ostatní obory, blokery.
   Když se ptá na něco konkrétního („co udělal mechanik“ = 01_MECH), odpověz hlavně na to.
4. Pak pokračuj v práci. Starší záznamy v `<obor>/log/` a soubory na síťovém disku otevírej jen když jsou opravdu potřeba.
5. Na konci práce (nebo když uživatel řekne, že končí) nabídni jednou větou /kpl:save.
