---
name: save
description: Uloží/předá kontext práce na projektu do repa projektu na Forgeji, aby na ni mohl navázat kolega nebo další session. Když repo projektu ještě neexistuje, založí ho. Použij na /kpl:save, při „ulož to", „ulož kontext", „předej to kolegovi", „končím", nebo když o uložení požádá hook KPL kontext.
argument-hint: "[číslo projektu] [obor] [auto]"
allowed-tools: Bash(powershell.exe *) PowerShell Read Write(~/.kpl-kontext/projects/**) Edit(~/.kpl-kontext/projects/**) AskUserQuestion
---

# Uložení kontextu projektu

Argumenty: $ARGUMENTS. Slovo `auto` = bez otázek (jen když projekt i obor jsou jasné).
Příkaz níže zkracuji jako `ctx` = `powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$HOME/.kpl-kontext/ctx.ps1"`.

Zápis čte Claude kolegů a platí za každý řádek tokeny: **krátce, fakticky, odrážky.**

## 1. O jaký projekt a obor jde
- Projekt = číslo z argumentů, jinak projekt, na kterém se v konverzaci pracuje (načtený přes kpl:load).
  **Když ho nevíš jistě, zeptej se** („Pro jaký projekt (číslo zakázky) to uložit?“). Nehádej.
- Obor = z argumentů nebo z konverzace (01_MECH, 02_SW, 03_SIM, 04_ELE, 05_3DP); má-li uživatel jen jeden, doplní se sám.

## 2. Příprava
`ctx prepare <číslo> [-Obor <obor>]`
- `REPO_MISSING` → projekt ještě nemá repo. Zeptej se v **jedné** otázce: potvrzení čísla projektu + název zakázky (zákazník/předmět). Pak `ctx create <číslo> -Title "<název>"` a znovu `prepare`. Bez potvrzení repo nezakládej.
- `OBOR_NEEDED` → zeptej se nebo odvoď z konverzace a spusť znovu s `-Obor`.
- Jinak dostaneš `LOG_PATH`, `CONTEXT_PATH`, `README_PATH`, `LOG_TEMPLATE`, limity a **aktuální context.md oboru z repa**.

## 3. Doptání (ne v režimu auto)
Ukaž návrh zápisu v 3–6 odrážkách a v **jedné** zprávě se doptej jen na to, co z konverzace nevíš a je pro předání důležité (max 3 otázky): komu předáváš / kdo dělá další krok, co je hotové vs. rozpracované, rozhodnutí nebo problém, o kterém má vědět jiný obor. Když je vše jasné, jen „Uložit takto?“.

## 4. Zápis (Write/Edit)
- **LOG_PATH** – nový soubor podle LOG_TEMPLATE (≤ 30 řádků), prázdné sekce vynech.
- **CONTEXT_PATH** – přepiš celý: vezmi aktuální obsah z kroku 2 a promítni změny. Pokud začíná řádkem `<!-- prazdne`, ten řádek smaž. `## Souhrn` max 3 řádky (čtou ho ostatní obory). Do `## Pro ostatní obory` dej, co potřebuješ od jiných oborů nebo co je pro ně důležité (`@login`/obor). Hotové úkoly max 5 posledních.
- **README_PATH** – jen u nového projektu (vyplň stručně, neznámé nech `?`) nebo když se změnil trvalý fakt (termín, zákazník, rozhodnutí napříč obory).

## 5. Odeslání
`ctx commit <číslo> -Message "<číslo> <obor>: <shrnutí do 60 znaků>"`
- `OK` → oznam jednou větou (s odkazem na repo).
- `LIMIT` → zkrať uvedené soubory, commit znovu.
- `SECRET` → odstraň hesla/tokeny (napiš jen, kde je údaj uložen), commit znovu.
- `CONFLICT` → otevři vypsané soubory, slouč obě verze (zachovej obsah obou, smaž značky `<<<<<<<`/`=======`/`>>>>>>>`), pak `ctx continue <číslo>`.
- `ERROR PUSH` / `ERROR OFFLINE` → změny zůstaly lokálně, řekni to uživateli; odešlou se při příštím uložení.

## Pravidla zápisu
- osoby `@login`, data `YYYY-MM-DD`, úkol = `- [ ] @kdo: co — proč/na co čeká`
- cesty na síťový disk místo obsahu souborů; do repa se ukládá jen Markdown
- zapisuj jen to, co kolega nevyčte ze souborů: rozhodnutí a proč, problémy, co zbývá, na co pozor
- žádná hesla, tokeny, osobní údaje
