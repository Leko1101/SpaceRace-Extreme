#!/bin/bash
# Prüft alle Skripte auf Fehler. Aufruf im Projektordner: tests/check.sh
# Eigener Datenordner: Godot legt auch beim bloßen Prüfen Protokolle an, die gehören nicht neben die Spielstände.
XDG_DATA_HOME=$(mktemp -d); export XDG_DATA_HOME
trap 'rm -rf "$XDG_DATA_HOME"' EXIT
for f in scripts/*.gd; do
	timeout 20 godot --headless --path . --check-only -s "$f" 2>&1 | grep -A1 'SCRIPT ERROR\|Parse Error' | sed "s|^|$f: |" &
done | sort -u | head -40
