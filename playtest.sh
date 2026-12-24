#!/bin/bash
# Startet den Playtest im Vollbild und zeigt danach die Auswertung.
cd "$(dirname "$(readlink -f "$0")")" || exit 1
data="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/SpaceRace Koop Werkstatt/playtest"
mkdir -p "$data"
stamp=$(date +%Y-%m-%dT%H-%M-%S)
godot --fullscreen --path . "$@" 2>&1 | tee "$data/$stamp.log"
echo
python3 tools/auswertung.py | tee "$data/$stamp.txt"
echo
echo "Aufzeichnung gespeichert in: $data"
