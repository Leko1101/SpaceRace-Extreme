#!/bin/bash
# Führt die automatischen Tests aus, lokal und auf GitHub. Endet mit 1 bei Fehlern.
# Aufruf im Projektordner: tests/ci.sh logik|oberflaeche|hangar|hoehepunkte|menues
# "oberflaeche" startet die drei letzten zusammen. Sie brauchen Xvfb und öffnen keine Fenster.
# Spielstände bleiben unberührt.
teil=${1:?logik, oberflaeche, hangar, hoehepunkte oder menues}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export tmp

# Läuft in einem eigenen Datenordner. Skriptfehler zählen auch, wenn Godot mit 0 endet.
lauf() {
	name=$1; shift
	mkdir -p "$tmp/$name"
	XDG_DATA_HOME=$tmp/$name timeout "${ZEIT:-300}" "$@" > "$tmp/$name.log" 2>&1
	code=$?
	if [ $code -ne 0 ] || grep -qE 'SCRIPT ERROR|Parse Error|^FEHLER' "$tmp/$name.log"; then
		echo "FEHLER  $name (Code $code)"
		grep -E -A3 'SCRIPT ERROR|Parse Error|FEHLER' "$tmp/$name.log" | head -40
		tail -15 "$tmp/$name.log"
		touch "$tmp/fehler"
	else
		echo "ok      $name"
	fi
}
export -f lauf

# Eigener unsichtbarer Bildschirm je Test, Xvfb sucht sich eine freie Nummer.
# Aufruf: bild TEST [TEIL], wenige Zeichenfäden, damit mehrere Tests nebeneinander Platz haben.
bild() {
	id=$1${2:+_$2}
	Xvfb -displayfd 3 -screen 0 1280x720x24 3> "$tmp/$id.display" 2> /dev/null &
	server=$!
	for _ in $(seq 50); do [ -s "$tmp/$id.display" ] && break; sleep 0.1; done
	DISPLAY=:$(cat "$tmp/$id.display") WAYLAND_DISPLAY='' LP_NUM_THREADS=2 ZEIT=900 lauf "$id" godot --display-driver x11 --audio-driver Dummy --path . -s "tests/$1.gd" -- $2
	kill $server
}
export -f bild

# Die Teile eines Tests sind unabhängig, je zwei Kerne läuft einer.
teile() {
	case $1 in
	hangar) printf 'hangar %s\n' klicks0 klicks1 klicks2 wege wild texte ;;
	hoehepunkte) printf 'hoehepunkte %s\n' summen viele verfliegen funken gebote haelften eingaben duell zufall ;;
	menues) echo menues ;;
	esac
}
nebeneinander() { xargs -P "$(( ($(nproc) + 1) / 2 ))" -I{} bash -c 'bild {}'; }

godot --headless --path . --import > "$tmp/import.log" 2>&1 || { cat "$tmp/import.log"; exit 1; }

case $teil in
logik)
	fehler=$(tests/check.sh)
	[ -z "$fehler" ] || { echo "$fehler"; touch "$tmp/fehler"; }
	{
		echo "meldungen godot --headless --path . -s tests/meldungen.gd"
		echo "wirtschaft godot --headless --path . -s tests/wirtschaft.gd"
		grep -oP '^func t_\K\w+' tests/bots.gd | while read -r t; do
			echo "bot_$t godot --headless --path . -s tests/bots.gd -- $t"
		done
	} | xargs -P "$(nproc)" -I{} bash -c 'lauf {}'
	;;
oberflaeche) for t in hangar hoehepunkte menues; do teile $t; done | nebeneinander ;;
hangar | hoehepunkte | menues) teile "$teil" | nebeneinander ;;
*) echo "Unbekannt: $teil"; exit 1 ;;
esac
[ ! -e "$tmp/fehler" ]
