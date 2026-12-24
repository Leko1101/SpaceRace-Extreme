#!/bin/bash
# Fliegt alle Bots nebeneinander, jeder mit eigenem Datenordner. Aufruf: tests/bots.sh [ZIELORDNER] [NAME ...]
# Ohne Namen laufen alle. Endet mit 1, wenn eine Prüfung oder ein Skript scheitert. Die Ausgaben liegen in ZIELORDNER.
cd "$(dirname "$(readlink -f "$0")")/.." || exit 1
ziel=$(realpath -m "${1:-$(mktemp -d)}"); shift
mkdir -p "$ziel"
if [ $# -gt 0 ]; then namen=("$@"); else
	mapfile -t namen < <(grep -o '^func t_[a-z0-9_]*' tests/bots.gd | sed 's/func t_//' | grep -v '^schirm$')
	namen+=("schirm 0" "schirm 1" "schirm 2" "schirm 3" "schirm 4")
fi
export ziel
printf '%s\n' "${namen[@]}" | xargs -P 8 -d '\n' -I{} bash -c '
	n="{}"; daten=$(mktemp -d); datei="$ziel/${n// /_}.txt"
	XDG_DATA_HOME=$daten timeout 180 godot --headless --path . -s tests/bots.gd -- $n > "$datei" 2>&1; ende=$?
	rm -rf "$daten"
	if [ $ende != 0 ] || grep -q "SCRIPT ERROR\|Parse Error" "$datei"; then echo "FEHLER  $n"; grep -m3 -A1 "FEHLER\|SCRIPT ERROR\|Parse Error" "$datei"; else echo "ok      $n"; fi' | tee "$ziel/uebersicht.txt"
! grep -q '^FEHLER' "$ziel/uebersicht.txt"
