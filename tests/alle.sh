#!/bin/bash
# Startet mehrere Oberflächentests nebeneinander, jeder mit eigenem Datenordner. Es gehen dabei kurz mehrere Fenster auf.
# Aufruf: tests/alle.sh ZIELORDNER "hangar klicks0" "hangar wege" "menues" "ui flug" ...
cd "$(dirname "$(readlink -f "$0")")/.." || exit 1
ziel=$(realpath -m "$1"); shift; mkdir -p "$ziel"; export ziel
printf '%s\n' "$@" | xargs -P 6 -d '\n' -I{} bash -c '
	n="{}"; daten=$(mktemp -d); datei="$ziel/${n// /_}.txt"; read -r skript rest <<< "$n"
	XDG_DATA_HOME=$daten SHOTS=$ziel timeout 420 godot --audio-driver Dummy --resolution 1280x720 --position 0,0 --path . -s "tests/$skript.gd" -- $rest > "$datei" 2>&1; ende=$?
	rm -rf "$daten"
	if [ $ende != 0 ] || grep -q "SCRIPT ERROR\|Parse Error\|^FEHLER" "$datei"; then echo "FEHLER  $n"; grep -m6 -A2 "FEHLER\|SCRIPT ERROR\|Parse Error" "$datei"; else echo "ok      $n"; fi' | tee "$ziel/uebersicht.txt"
! grep -q "^FEHLER" "$ziel/uebersicht.txt"
