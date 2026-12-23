#!/bin/bash
# Fotografiert alle wichtigen Bildschirme und Flugzustände. Das Spiel öffnet dabei kurz mehrere Fenster.
# Aufruf im Projektordner: tests/fotos.sh ZIELORDNER [1280x720] [ohnepad]
# Spielstände bleiben unberührt, jede Gruppe bekommt einen eigenen Datenordner.
[ -n "$1" ] || { sed -n 2,4p "$0"; exit 1; }
mkdir -p "$1" && ziel=$(realpath "$1") || exit 1
groesse=${2:-1280x720}
for gruppe in ${GRUPPEN:-bildschirme hangar start all heim mond fluege welt wetter}; do
	(
		daten=$(mktemp -d)
		XDG_DATA_HOME=$daten SHOTS=$ziel timeout 240 godot --audio-driver Dummy --resolution "$groesse" --position 0,0 --path . -s tests/fotos.gd -- "$gruppe" $3 2>&1 \
			| grep -v '^Godot\|^OpenGL\|^$\|leaked\|still in use\|at: \(cleanup\|clear\)'
		rm -rf "$daten"
	) &
done
wait
