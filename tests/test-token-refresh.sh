#!/usr/bin/env bash
# Test obnovy OAuth tokenu (Git Credential Manager + Forgejo): 1x prihlaseni (muze otevrit prohlizec),
# pak N-krat simulovane vyprseni access tokenu -> GCM ho musi obnovit pres refresh token bez prohlizece.
# Token se nikdy nevypisuje.   Pouziti: bash tests/test-token-refresh.sh [host] [pocet]
set -u
H="${1:-git.kpl-design.cz}"; N="${2:-3}"
cred_in() { printf 'protocol=https\nhost=%s\n\n' "$H"; }
tok_of() { echo "$1" | sed -n 's/^password=//p'; }
api() { curl -s -o /dev/null -w '%{http_code}' --max-time 20 -H "Authorization: Bearer $1" "https://$H/api/v1/user"; }

echo "[0] Forgejo web: HTTP $(curl -s -o /dev/null -w '%{http_code}' --max-time 15 "https://$H/")"
OUT=$(cred_in | git credential fill 2>/dev/null); TOK=$(tok_of "$OUT")
[ -z "$TOK" ] && { echo "PRIHLASENI SELHALO"; exit 1; }
code=$(api "$TOK")
if [ "$code" != 200 ]; then
    # ulozeny token je stary/neplatny (napr. po zmene JWT_SECRET) -> zahodit a prihlasit znovu
    printf '%s\n\n' "$OUT" | git credential reject
    OUT=$(cred_in | git credential fill 2>/dev/null); TOK=$(tok_of "$OUT"); code=$(api "$TOK")
fi
echo "[1] prihlaseni: /api/v1/user -> HTTP $code"
[ "$code" = 200 ] || exit 1
printf '%s\n\n' "$OUT" | git credential approve

ok=0
for i in $(seq 1 "$N"); do
    printf '%s\n\n' "$OUT" | git credential reject            # simulace vyprseni access tokenu
    OUT=$(cred_in | GCM_INTERACTIVE=never git credential fill 2>&1); NEW=$(tok_of "$OUT")
    if [ -z "$NEW" ]; then echo "[2.$i] OBNOVA SELHALA: $(echo "$OUT" | grep -i -m1 'error\|fatal\|cannot')"; break; fi
    printf '%s\n\n' "$OUT" | git credential approve
    echo "[2.$i] obnoveno bez prohlizece, /api/v1/user -> HTTP $(api "$NEW")"; ok=$((ok + 1))
done
unset TOK NEW OUT
if [ "$ok" -eq "$N" ]; then echo "VYSLEDEK: OK ($N/$N obnov)"; else echo "VYSLEDEK: SELHALO ($ok/$N)"; exit 1; fi
