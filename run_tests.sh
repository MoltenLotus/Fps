#!/usr/bin/env bash
# Esegue le prove. Uso:
#   ./run_tests.sh                tutte (circa 6 minuti: R15 dura 5 minuti reali)
#   ./run_tests.sh rapida         tutte tranne le due prove di rete lunghe (meno di 2 minuti)
#   ./run_tests.sh rete arena     solo le suite indicate
#   ./run_tests.sh movimento:r5   solo le prove il cui nome contiene "r5"
# Esce con 0 se tutto passa, 1 se qualcosa fallisce, 3 se qualche prova non si è potuta eseguire. Motore: variabile GODOT, o "godot" nel PATH.
set -u
cd "$(dirname "$0")"
GODOT="${GODOT:-$([ -x "$HOME/tools/godot" ] && echo "$HOME/tools/godot" || { [ -x /home/user/tools/godot ] && echo /home/user/tools/godot; } || command -v godot || true)}"
[ -n "$GODOT" ] || { echo "Godot non trovato: imposta la variabile GODOT."; exit 1; }

# Le suite che misurano tempi reali girano dopo quelle di solo calcolo, per non contendersi il processore.
RAPIDE=(movimento scivolata armi partita bot arena comandi rete mira hud grafica suoni)
A_TEMPO=(interfaccia processi prestazioni)
LUNGHE=(qualita resistenza)
case "${1:-tutte}" in
  tutte) gruppi=("${RAPIDE[*]}" "${A_TEMPO[*]}" "${LUNGHE[*]}") ;;
  rapida) gruppi=("${RAPIDE[*]}" "${A_TEMPO[*]}") ;;
  *) gruppi=("$*") ;;
esac

LOG="$(mktemp -d /tmp/prove_fps.XXXXXX)"
trap 'kill $(jobs -p) 2>/dev/null' INT TERM
"$GODOT" --headless --path . --import >"$LOG/import.txt" 2>&1
if grep -q "SCRIPT ERROR" "$LOG/import.txt"; then cat "$LOG/import.txt"; exit 1; fi

esito=0; passate=0; fallite=0; saltate=0; inizio=$(date +%s)
for gruppo in "${gruppi[@]}"; do
  declare -A pid=()
  for s in $gruppo; do
    nome="${s%%:*}"; filtro=""; [[ "$s" == *:* ]] && filtro="${s#*:}"
    # Ogni suite ha la sua cartella utente, così possono girare insieme.
    XDG_DATA_HOME="$LOG/dati_$nome" timeout 900 "$GODOT" --headless --no-header --path . -s tests/run.gd -- "$nome" $filtro >"$LOG/$nome.txt" 2>&1 &
    pid[$s]=$!
  done
  for s in $gruppo; do
    nome="${s%%:*}"; wait "${pid[$s]}"; codice=$?
    echo "== $nome"
    grep -E "^(PASS|FAIL|SALTATA|SUITE|     [-!]|Suite)" "$LOG/$nome.txt"
    passate=$((passate + $(grep -c "^PASS" "$LOG/$nome.txt")))
    fallite=$((fallite + $(grep -c "^FAIL" "$LOG/$nome.txt")))
    saltate=$((saltate + $(grep -c "^SALTATA" "$LOG/$nome.txt")))
    # Un errore di script interrompe la prova in silenzio: vale come fallimento.
    if grep -q "SCRIPT ERROR" "$LOG/$nome.txt"; then echo "ERRORI DI SCRIPT:"; grep -A4 "SCRIPT ERROR" "$LOG/$nome.txt"; codice=1; fi
    grep -q "^SUITE" "$LOG/$nome.txt" || { echo "La suite non è arrivata in fondo."; codice=1; }
    [ "$codice" -eq 0 ] || [ "$codice" -eq 3 ] || esito=1
  done
  unset pid
done
echo
echo "RIEPILOGO: $passate prove passate, $fallite fallite, $saltate non eseguite, $(( $(date +%s) - inizio )) s. Registri: $LOG"
if [ $esito -ne 0 ]; then echo "ESITO: FALLITO"; exit 1; fi
if [ $saltate -ne 0 ]; then echo "ESITO: INCOMPLETO, $saltate prove non eseguite"; exit 3; fi
echo "ESITO: TUTTO PASSATO"
