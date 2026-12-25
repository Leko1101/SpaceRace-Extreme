extends "res://tests/ui/helfer.gd"
## Vorlage für einen UI-Test. Eine eigene Datei je Bildschirm anlegen und test() schreiben. Lauf: tests/ci.sh ui NAME.
## Der Test läuft auf GitHub von selbst mit. Kurz halten, denn jede Sekunde kostet dort Zeit.
## Bilder zum Ansehen: XDG_DATA_HOME=$(mktemp -d) SHOTS=/ordner godot --path . -s tests/ui/NAME.gd
## Wer Bildpunkte prüft, schreibt in eine eigene Zeile: ## lauf: takt bild

func test() -> void:
	fresh(); await begin()
	check(main.state == "spiel", "Nach der Besprechung ist die Werkstatt nicht offen, sondern %s" % main.state)
	for p in 2: check(main.views[p].mode == "hangar", "Person %d steht nicht in der Werkstatt" % (p + 1))
	await press(0, "menu")
	check(main.state == "pause", "Die Menütaste öffnet keine Pause")
	await shot("beispiel_pause")
