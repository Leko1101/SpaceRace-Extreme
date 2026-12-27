#!/bin/bash
# Startet den Playtest im Vollbild und zeigt danach die Auswertung.
cd "$(dirname "$(readlink -f "$0")")" || exit 1
# Der Name bestimmt den Speicherordner. Eine override.cfg nur auf diesem Rechner geht vor, wie im Spiel selbst.
name=$(cat override.cfg project.godot 2>/dev/null | sed -n 's/^config\/name="\(.*\)"$/\1/p' | head -1)
if [ "$(uname)" = Darwin ]; then # Auf dem Mac liegt der Speicherordner woanders, und Godot ist ein Programm statt eines Befehls.
	data="$HOME/Library/Application Support/Godot/app_userdata/$name/playtest"
	for app in ./Godot.app ../Godot.app /Applications/Godot.app "$HOME/Applications/Godot.app"; do
		[ -x "$app/Contents/MacOS/Godot" ] && mac="$app/Contents/MacOS/Godot" && break
	done
else
	data="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/$name/playtest"
fi
godot=${GODOT:-$(command -v godot || echo "$mac")}
[ -n "$godot" ] || { echo "Godot 4.7 fehlt: https://godotengine.org/download"; exit 1; }
mkdir -p "$data"
stamp=$(date +%Y-%m-%dT%H-%M-%S)
[ -d .godot ] || "$godot" --headless --path . --import > /dev/null 2>&1 # nur beim ersten Mal
"$godot" --fullscreen --path . "$@" 2>&1 | tee "$data/$stamp.log"
echo
if [ "$(uname)" = Darwin ] && [ "$(command -v python3)" = /usr/bin/python3 ] && ! xcode-select -p > /dev/null 2>&1; then
	echo "Ohne Python gibt es hier keine Auswertung, die Aufzeichnung ist trotzdem da." # sonst öffnet der Mac ein Installationsfenster
else
	python3 tools/auswertung.py | tee "$data/$stamp.txt"
fi
echo
echo "Aufzeichnung gespeichert in: $data"
