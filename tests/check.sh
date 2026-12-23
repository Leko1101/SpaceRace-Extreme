#!/bin/bash
# Prüft alle Skripte auf Fehler. Aufruf im Projektordner: tests/check.sh
ok=0
for f in scripts/*.gd; do
	timeout 20 godot --headless --path . --check-only -s "$f" 2>&1 | grep -A1 'SCRIPT ERROR\|Parse Error' | sed "s|^|$f: |" &
done | sort -u | head -40
