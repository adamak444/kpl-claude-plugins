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
V Claude Desktop: **Nastavení → Plugins → Add → Add marketplace** → zadat `adamak444/kpl-claude-plugins`
→ u pluginu **kpl** zvolit instalaci. Pak otevřít novou session v záložce **Code** (lokální). Claude se sám
zeptá na váš obor a při prvním použití otevře prohlížeč: **Přihlásit přes Microsoft → Povolit**.

- Potřebuje **Git for Windows**.
- Funguje v záložce Code v Claude Desktop a v Claude Code v terminálu; ne v běžném chatu ani Coworku.
- V Claude Code (terminál) lze i příkazy: `/plugin marketplace add adamak444/kpl-claude-plugins` a `/plugin install kpl@kpl`.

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
.claude-plugin/marketplace.json   marketplace
plugins/kpl/                      plugin: config.json, hooks/, skills/, scripts/ (PowerShell 5.1), templates/
deploy/managed-settings.example.json
docs/NAVRH.md                     (jen v interním repu)
tests/                            test-local.sh (bez Forgeja), test-token-refresh.sh (obnova tokenu)
tools/publish-github.sh           publikace pluginu na GitHub (jen v interním repu)
```
Místní data uživatele: `%USERPROFILE%\.kpl-kontext\` (`projects\<číslo>` = klony, `user.json`, `state.json`).
