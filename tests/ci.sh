#!/bin/bash
# Führt die automatischen Tests aus, lokal und auf GitHub. Endet mit 1 bei Fehlern.
# Aufruf im Projektordner: tests/ci.sh alles|logik|oberflaeche|hangar|hoehepunkte|menues|station|ui [TEILE des Tests]
# "alles" ist der Lauf auf GitHub. "oberflaeche" sind die fünf letzten, "hangar klicks0 wege" nur diese Teile davon.
# Neue Dateien in tests/bots/ und tests/ui/ laufen von selbst mit, siehe dort beispiel.gd.
# Es laufen nie mehr Tests nebeneinander, als es Kerne gibt. Die Oberfläche braucht Xvfb und öffnet keine Fenster.
# Spielstände bleiben unberührt.
teil=${1:?alles, logik, oberflaeche, hangar, hoehepunkte, menues, station oder ui}
shift
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export tmp
export XDG_DATA_HOME=$tmp/daten       # auch Import und check.sh schreiben nichts in den echten Ordner
mkdir -p "$XDG_DATA_HOME"

# Läuft in einem eigenen Datenordner. Skriptfehler zählen auch, wenn Godot mit 0 endet.
lauf() {
	name=$1; shift
	mkdir -p "$tmp/$name"
	von=$SECONDS
	XDG_DATA_HOME=$tmp/$name timeout "${ZEIT:-300}" "$@" > "$tmp/$name.log" 2>&1
	code=$?
	if [ $code -ne 0 ] || grep -qE 'SCRIPT ERROR|Parse Error|^FEHLER' "$tmp/$name.log"; then
		echo "FEHLER  $name (Code $code)"
		grep -E -A3 'SCRIPT ERROR|Parse Error|FEHLER' "$tmp/$name.log" | head -40
		tail -15 "$tmp/$name.log"
		touch "$tmp/fehler"
	else
		echo "ok      $name  $((SECONDS - von)) s  $(grep -oP '\d+ Prüfungen' "$tmp/$name.log" | tail -1)"
	fi
}
export -f lauf

# Eigener unsichtbarer Bildschirm je Test, Xvfb sucht sich eine freie Nummer.
# "blind" lässt nur das Ausmalen der Bildpunkte weg, das ohne Grafikkarte fast die ganze Zeit kostet. Zeichenbefehle,
# Klickflächen, Eingaben und Prüfungen bleiben gleich. Wer Bildpunkte liest (get_image, pic), braucht "bild",
# denn blind sehen alle Bilder gleich aus. Mit "takt" davor vergeht je Bild
# genau 1/60 s Spielzeit, egal wie langsam der Rechner ist: für Tests, die auf Zeit fliegen oder Bilder vergleichen.
schirm() {
	fest=; [ "$1" = takt ] && { fest="--fixed-fps 60"; shift; }
	art=$1 test=$2 name=${2//\//_}${3:+_$3}; shift 2
	Xvfb -displayfd 3 -screen 0 1280x720x24 3> "$tmp/$name.display" 2> /dev/null &
	server=$!
	for _ in $(seq 50); do [ -s "$tmp/$name.display" ] && break; sleep 0.1; done
	[ "$art" = blind ] && export GALLIUM_NOOP=1
	export LP_NUM_THREADS=1 LIBGL_ALWAYS_SOFTWARE=1 __GLX_VENDOR_LIBRARY_NAME=mesa
	DISPLAY=:$(cat "$tmp/$name.display") WAYLAND_DISPLAY='' ZEIT=900 lauf "$name" godot --display-driver x11 --audio-driver Dummy $fest --path . -s "tests/$test.gd" ${1:+-- "$@"}
	kill $server
}
export -f schirm

# Alle Teile der Oberfläche, die langen zuerst.
teile() {
	cat <<-ENDE
		schirm blind hangar klicks0
		schirm blind hangar klicks1
		schirm blind hangar klicks2
		schirm bild menues rest
		schirm takt bild hoehepunkte haelften
		schirm blind menues wege
		schirm blind menues neu
		schirm blind menues versionen
		schirm blind menues verteilung
		schirm blind hoehepunkte summen viele verfliegen eingaben woche projekte zufall
		schirm takt blind station
		schirm blind hangar wege
		schirm blind hangar wild
		schirm bild hangar texte
		schirm blind hangar team
		schirm blind hangar plaetze
	ENDE
	# Jede Datei in tests/ui/ ist ein Test. Die Zeile "## lauf: takt bild" darin bestimmt die Art, ohne sie gilt "takt blind".
	for f in tests/ui/*.gd; do
		[ "$f" = tests/ui/helfer.gd ] && continue
		art=$(grep -oP '^## lauf: \K[a-z ]+$' "$f" | head -1)
		echo "schirm ${art:-takt blind} ui/$(basename "$f" .gd)"
	done
}

# Die Bots sind die Funktionen t_* in tests/bots/.
logik() {
	echo "lauf wirtschaft godot --headless --path . -s tests/wirtschaft.gd"
	grep -hoP '^func t_\K\w+' tests/bots/*.gd | sort -u | while read -r t; do
		echo "lauf bot_$t godot --headless --path . -s tests/bots.gd -- $t"
	done
	echo "lauf meldungen godot --headless --path . -s tests/meldungen.gd"
	echo "lauf aufschlag godot --headless --path . -s tests/aufschlag.gd"
}

godot --headless --path . --import > "$tmp/import.log" 2>&1 || { cat "$tmp/import.log"; exit 1; }

if [ "$teil" = logik ] || [ "$teil" = alles ]; then
	fehler=$(tests/check.sh)
	# Mit einem Syntaxfehler hinge jeder Bot bis zur Zeitgrenze
	[ -z "$fehler" ] || { echo "$fehler"; exit 1; }
fi
case $teil in
ui)
	if [ $# -eq 0 ]; then teile | grep ' ui/'; fi
	for t in "$@"; do teile | grep " ui/$t$" || echo "echo Unbekannt: ui/$t; touch $tmp/fehler"; done
	;;
alles) teile; logik ;;
logik) logik ;;
oberflaeche) teile ;;
hangar | hoehepunkte | menues | station)
	if [ $# -eq 0 ]; then teile | grep " $teil\b"; fi
	for t in "$@"; do
		art=$(teile | grep " $teil\b.* $t\b" | sed "s/^\s*schirm \(.*\) $teil.*/\1/")
		echo "schirm ${art:-bild} $teil $t"
	done
	;;
*) echo "echo Unbekannt: $teil; touch $tmp/fehler" ;;
esac | xargs -P "$(nproc)" -d '\n' -I{} bash -c '{}'
[ ! -e "$tmp/fehler" ]
