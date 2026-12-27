#!/bin/bash
# Spielt die Tests in einer anderen Sprache und nennt jeden Text auf dem Bildschirm, dem etwas fehlt. Endet mit 1, wenn einer fehlt.
# Aufruf im Projektordner: tests/sprache.sh en|es [wie bei tests/ci.sh, ohne Angabe oberflaeche]
# Viele Tests messen dabei auch, ob die übersetzten Texte passen.
sprache=${1:?en oder es}; shift
liste=$(mktemp)
SPRACHE=$sprache SPRACHE_FEHLT=$liste tests/ci.sh "${@:-oberflaeche}"
code=$?
# Was nur in den Tests vorkommt, etwa die erfundenen Projekte in tests/attrappen/, braucht keine Übersetzung.
fehlt=$(sort -u "$liste" | while IFS= read -r t; do grep -rqF -- "$t" tests/ || echo "ohne Übersetzung: $t"; done)
rm "$liste"
[ -z "$fehlt" ] || echo "$fehlt"
[ $code -eq 0 ] && [ -z "$fehlt" ]
