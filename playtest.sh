#!/bin/bash
# Startet den Playtest im Vollbild und zeigt danach die Auswertung.
cd "$(dirname "$(readlink -f "$0")")" || exit 1
# Der Name bestimmt den Speicherordner. Eine override.cfg nur auf diesem Rechner geht vor, wie im Spiel selbst.
name=$(cat override.cfg project.godot 2>/dev/null | sed -n 's/^config\/name="\(.*\)"$/\1/p' | head -1)
data="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/$name/playtest"
mkdir -p "$data"
stamp=$(date +%Y-%m-%dT%H-%M-%S)
godot --fullscreen --path . "$@" 2>&1 | tee "$data/$stamp.log"
echo
python3 tools/auswertung.py | tee "$data/$stamp.txt"
echo
echo "Aufzeichnung gespeichert in: $data"
