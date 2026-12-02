#!/usr/bin/env bash
# Lokalni end-to-end test pluginu bez Forgeja: "remote" = adresar s bare repy, dva simulovani uzivatele.
# Spusteni (Git Bash):  bash tests/test-local.sh [pracovni_adresar]
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
W="${1:-$(mktemp -d)}"; rm -rf "$W"; mkdir -p "$W/remotes"; cd "$W"
P="powershell.exe -NoProfile -ExecutionPolicy Bypass -File"
fails=0
check() { if echo "$2" | grep -q -- "$3"; then echo "  ok   $1"; else echo "  FAIL $1 (cekano: $3)"; echo "$2" | sed 's/^/       | /'; fails=$((fails+1)); fi; }

cp -r "$ROOT/plugins/kpl" plugin
REM="$(cygpath -m "$PWD/remotes")"
sed -i "s#\"testRemoteDir\": \"\"#\"testRemoteDir\": \"$REM\"#; s#\"enforceSetup\": \"soft\"#\"enforceSetup\": \"hard\"#; s#\"reminderMinutes\": 60#\"reminderMinutes\": 0#" plugin/config.json
A="$(cygpath -w "$PWD/homeA")"; B="$(cygpath -w "$PWD/homeB")"
a() { KPL_KONTEXT_HOME="$A" $P homeA/ctx.ps1 "$@"; }
b() { KPL_KONTEXT_HOME="$B" $P homeB/ctx.ps1 "$@"; }
hookA() { KPL_KONTEXT_HOME="$A" $P "plugin/scripts/$1"; }

echo "[1] prvni spusteni / setup"
out=$(echo '{"source":"startup"}' | hookA session-start.ps1); check "SessionStart vynuti setup" "$out" "kpl:setup"
out=$(echo '{"prompt":"ahoj"}' | hookA prompt-gate.ps1); check "hard gate blokuje" "$out" '"decision":"block"'
out=$(echo '{"prompt":"/kpl:setup"}' | hookA prompt-gate.ps1); check "hard gate pusti /kpl:setup" "[$out]" '^\[\]$'
out=$(KPL_KONTEXT_HOME="$A" $P homeA/setup.ps1); check "setup OK" "$out" "OK: pripojeno"; check "setup chce obor" "$out" "OBOR_MISSING"
out=$(KPL_KONTEXT_HOME="$A" $P homeA/setup.ps1 -Obor "SW"); check "setup -Obor (zkratka)" "$out" "OBORY: 02_SW"
out=$(KPL_KONTEXT_HOME="$A" $P homeA/setup.ps1 -Obor "XYZ"); check "neznamy obor" "$out" "BAD_OBOR"
mkdir -p homeB; cp homeA/*.ps1 homeB/
KPL_KONTEXT_HOME="$B" $P homeB/setup.ps1 -Obor "01_MECH" >/dev/null
sed -i 's/"login": *"[^"]*"/"login":  "mechanik"/' homeB/user.json

echo "[2] ulozeni do noveho projektu (zalozeni repa)"
out=$(b load 1017); check "load neexistujiciho" "$out" "NOT_FOUND"
out=$(b prepare 1017); check "prepare -> REPO_MISSING" "$out" "^REPO_MISSING"
out=$(b create 1017 -Title "Hydraulický lis HL-40"); check "create" "$out" "^OK: zalozeno"
out=$(b create 1017 -Title "x"); check "create podruhe -> EXISTS" "$out" "^EXISTS"
git -C remotes/1017.git ls-tree -r --name-only main > tree.txt; out=$(cat tree.txt)
check "repo ma slozky oboru" "$out" "05_3DP/context.md"; check "repo ma README" "$out" "^README.md"
out=$(b prepare 1017); check "prepare: obor z profilu" "$out" "OBOR: 01_MECH"; check "prepare: prazdna sablona" "$out" "PRAZDNA SABLONA"
CTX=$(cygpath -u "$(echo "$out" | sed -n 's/^CONTEXT_PATH=//p' | tr -d '\r')"); LOG=$(cygpath -u "$(echo "$out" | sed -n 's/^LOG_PATH=//p' | tr -d '\r')")
cat > "$CTX" <<'EOF'
# 1017 / 01_MECH — stav 2026-12-02
## Souhrn (max 3 řádky — čtou ho ostatní obory)
- rám svařen, montáž HA čeká na ventily
## Úkoly ([ ] čeká, [~] rozpracováno, [x] hotovo — max 5 posledních hotových)
- [~] @mechanik: montáž HA
## Pro ostatní obory / čeká se na
- 02_SW: potřebuju adresy ventilů pro test (@a.fiala)
## Rozhodnutí (YYYY-MM-DD @kdo: co — proč)
- 2026-12-02 @mechanik: držák HA posunut o 15 mm — kolize s příčkou
EOF
printf -- "---\nkdo: @mechanik\nobor: 01_MECH\n---\n## Udělal(a) jsem\n- svařenec rámu hotový\n" > "$LOG"
echo "binarni data" > "$(dirname "$CTX")/vykres.step"
out=$(b commit 1017 -Message "1017 01_MECH: ram"); check "commit OK" "$out" "^OK"
out=$(git -C remotes/1017.git ls-tree -r --name-only main); check "jen .md v repu (bez .step)" "[$(echo "$out" | grep -c step)]" '\[0\]'

echo "[3] druhy obor nacte projekt"
out=$(a load 1017)
check "load: README" "$out" "===== README 1017"; check "load: cizi obor jen souhrn" "$out" "===== 01_MECH (souhrn + pro ostatni)"
check "load: pozadavek na SW" "$out" "adresy ventilů"; check "load: bez cizich detailu" "[$(echo "$out" | grep -c 'držák HA posunut')]" '\[0\]'
check "load: log mechanika" "$out" "01_MECH/log/"; check "load: prazdne obory vynechany" "[$(echo "$out" | grep -c '===== 03_SIM')]" '\[0\]'
out=$(echo '{"source":"startup"}' | hookA session-start.ps1); check "SessionStart vypise projekt" "$out" "stazene: 1017"

echo "[4] pojistky pri ukladani"
out=$(a prepare 1017); LOGA=$(cygpath -u "$(echo "$out" | sed -n 's/^LOG_PATH=//p' | tr -d '\r')"); CTXA=$(cygpath -u "$(echo "$out" | sed -n 's/^CONTEXT_PATH=//p' | tr -d '\r')")
seq 1 40 | sed 's/^/- radek /' > "$LOGA"; out=$(a commit 1017); check "limit delky" "$out" "^LIMIT"
printf -- "---\nkdo: @x\n---\n- PLC heslo: Tajne123\n" > "$LOGA"; out=$(a commit 1017); check "detekce hesla" "$out" "^SECRET"
printf -- "---\nkdo: @a.fiala\nobor: 02_SW\n---\n- adresy ventilů poslány\n" > "$LOGA"
sed -i '1d; s/^- $/- adresy ventilů: viz \\\\server\\1017\\io.xlsx/' "$CTXA"

echo "[5] soubeh: mechanik zmeni README driv"
sed -i 's/^zákazník: ?/zákazník: Strojírny A/' "homeA/projects/1017/README.md"
sed -i 's/^zákazník: ?/zákazník: Strojírny B/' "homeB/projects/1017/README.md"
out=$(b commit 1017 -Message "B"); check "B ulozi" "$out" "^OK"
out=$(a commit 1017 -Message "A"); check "A dostane CONFLICT" "$out" "^CONFLICT"
out=$(a continue 1017); check "continue odmitne znacky" "$out" "znacky konfliktu"
f="homeA/projects/1017/README.md"; grep -v '^<<<<<<<\|^=======\|^>>>>>>>' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
out=$(a continue 1017); check "continue po slouceni" "$out" "^OK"
out=$(git -C remotes/1017.git show main:README.md); check "remote bez znacek" "[$(echo "$out" | grep -c '^<<<<<<<')]" '\[0\]'
check "remote ma obe verze" "$out" "Strojírny A"; check "remote ma obe verze (B)" "$out" "Strojírny B"

echo "[6] mechanik vidi novinky od SW + Stop hook"
out=$(b load 1017); check "B vidi log od SW" "$out" "02_SW/log/"; check "B vidi souhrn SW" "$out" "===== 02_SW (souhrn + pro ostatni)"
out=$(echo '{"stop_hook_active":false}' | KPL_KONTEXT_HOME="$B" $P plugin/scripts/stop-reminder.ps1); check "Stop hook pripomene" "$out" '"decision":"block"'
out=$(echo '{"stop_hook_active":true}' | KPL_KONTEXT_HOME="$B" $P plugin/scripts/stop-reminder.ps1); check "Stop hook bez smycky" "[$out]" '^\[\]$'
out=$(a list); check "list" "$out" "^1017 | 1017 — Hydraulický lis"

echo; if [ $fails -eq 0 ]; then echo "VSE OK"; else echo "SELHALO: $fails"; exit 1; fi
