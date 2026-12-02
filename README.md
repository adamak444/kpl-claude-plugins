# KPL kontext – sdílený kontext projektů pro Claude Code

Plugin `kpl` předává kontext práce mezi lidmi, obory a sessions. Kontext každého projektu (zakázky) je v jeho
vlastním Git repu na firemním Forgeji; tento plugin je na GitHubu jen kvůli snadné instalaci.
Návrh a interní dokumentace: interní repo na Forgeji (`a.fiala/claude-plugins`).

| příkaz | co dělá |
|---|---|
| `/kpl:setup` | jednorázové přihlášení (Microsoft účet přes Forgejo), git identita, výběr oboru |
| `/kpl:load 1017` nebo „pokračujeme s 1017" | načte kartu projektu, stav oborů a novinky od posledně |
| `/kpl:save` nebo „ulož to" | doptá se (i na projekt, když není jasný), zapíše předání, při prvním uložení založí repo projektu |

## Instalace
Otevřete **PowerShell** (Start → napsat „PowerShell“) a vložte tento řádek:
```powershell
irm https://raw.githubusercontent.com/adamak444/kpl-claude-plugins/main/install.ps1 | iex
```
Pak zavřete a znovu otevřete Claude (Claude Desktop → záložka **Code**, nebo `claude` v terminálu). Claude se sám
zeptá na váš obor a při prvním použití otevře prohlížeč: **Přihlásit přes Microsoft → Povolit**.

- Nepotřebuje admin práva, nic neinstaluje do systému – jen přidá plugin do vašeho nastavení Claude
  (`%USERPROFILE%\.claude\settings.json`, záloha `settings.json.bak-kpl`).
- Potřebuje **Git for Windows** (skript to zkontroluje).
- Funguje v Claude Code (terminál) a v záložce Code v Claude Desktop (lokální session); ne v běžném chatu ani Coworku.
- Odinstalace: `& ([scriptblock]::Create((irm https://raw.githubusercontent.com/adamak444/kpl-claude-plugins/main/install.ps1))) -Uninstall`
- Ručně v Claude Code: `/plugin marketplace add adamak444/kpl-claude-plugins` a `/plugin install kpl@kpl`.

## Repo projektu na Forgeji (`KPL-context/<číslo>`)
```
README.md                         karta projektu (≤ 60 ř.)
01_MECH/ 02_SW/ 03_SIM/ 04_ELE/ 05_3DP/
  context.md                      stav oboru: souhrn, úkoly, pro ostatní obory, rozhodnutí (≤ 50 ř.)
  log/YYYY-MM-DD_HHMMSS_<login>.md   předávací záznam jedné session (≤ 30 ř.)
```
Do repa se ukládá jen Markdown (výkresy, modely a data zůstávají na síťovém disku).

## Struktura tohoto repa
```
install.ps1                       instalace jednim radkem (irm ... | iex)
.claude-plugin/marketplace.json   marketplace
plugins/kpl/                      plugin: config.json, hooks/, skills/, scripts/ (PowerShell 5.1), templates/
deploy/managed-settings.example.json
docs/NAVRH.md                     (jen v interním repu)
tests/                            test-local.sh (bez Forgeja), test-token-refresh.sh (obnova tokenu)
tools/publish-github.sh           publikace pluginu na GitHub (jen v interním repu)
```
Místní data uživatele: `%USERPROFILE%\.kpl-kontext\` (`projects\<číslo>` = klony, `user.json`, `state.json`).
