#!/usr/bin/env bash
# Crea build/windows/ProgettoFPS.exe (un solo file, dati compresi).
set -euo pipefail
cd "$(dirname "$0")"
GODOT="${GODOT:-$([ -x "$HOME/tools/godot" ] && echo "$HOME/tools/godot" || { [ -x /home/user/tools/godot ] && echo /home/user/tools/godot; } || command -v godot || true)}"
OUT=build/windows/ProgettoFPS.exe
rm -rf build/windows build/ProgettoFPS.sha256 && mkdir -p build/windows
touch build/.gdignore
"$GODOT" --headless --path . --import >/dev/null 2>&1
"$GODOT" --headless --path . --export-release "Windows" "$OUT" 2>&1 | tee build/esportazione.txt
if grep -q "SCRIPT ERROR\|^ERROR" build/esportazione.txt; then echo "Esportazione con errori."; exit 1; fi
[ -f "$OUT" ] || { echo "File non creato."; exit 1; }
[ "$(head -c 2 "$OUT")" = "MZ" ] || { echo "Il file non è un eseguibile Windows."; exit 1; }
byte=$(stat -c %s "$OUT")
echo "$OUT: $((byte / 1048576)) MB"
[ "$byte" -lt $((200 * 1048576)) ] || { echo "Oltre il limite di 200 MB."; exit 1; }
sha256sum "$OUT" >build/ProgettoFPS.sha256 # Le prove controllano che il file sia ancora questo.
