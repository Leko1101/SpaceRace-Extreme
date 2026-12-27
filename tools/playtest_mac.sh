#!/bin/bash
# Holt auf einem Mac Godot und das Spiel und startet den Playtest. Im Terminal:
#   curl -fsSL https://raw.githubusercontent.com/Leko1101/SpaceRace-Extreme/koop/tools/playtest_mac.sh | bash
# Beim nächsten Mal startet derselbe Befehl das vorhandene Spiel. Die neueste Fassung holt "| bash -s neu", Spielstände bleiben.
set -e
ordner=${ORDNER:-$HOME/SpaceRace-Koop-Playtest}
version=4.7.2-stable
summe=38aa16e5bba2083941fc5b3e54be0089bd4cc35e32415f5b9fd9a8a6a7b9818255d44532ea8ef94b5aef56c4b407c2d634fa4f657e4ebe681ebbf59b7bac69ca
mkdir -p "$ordner" && cd "$ordner"
if [ ! -x Godot.app/Contents/MacOS/Godot ]; then
	echo "Godot wird geladen, einmalig etwa 170 MB ..."
	curl -fL# -o godot.zip "https://github.com/godotengine/godot-builds/releases/download/$version/Godot_v${version}_macos.universal.zip"
	echo "$summe  godot.zip" | shasum -a 512 -c - > /dev/null || { echo "Godot kam beschädigt an, bitte noch einmal versuchen."; rm godot.zip; exit 1; }
	unzip -q godot.zip && rm godot.zip
fi
if [ ! -f spiel/project.godot ] || [ "$1" = neu ]; then
	echo "Das Spiel wird geladen ..."
	rm -rf laden && mkdir laden
	curl -fsSL https://codeload.github.com/Leko1101/SpaceRace-Extreme/tar.gz/refs/heads/koop | tar xz -C laden --strip-components 1
	rm -rf spiel && mv laden spiel
fi
export GODOT="$ordner/Godot.app/Contents/MacOS/Godot"
exec spiel/playtest.sh < /dev/null
