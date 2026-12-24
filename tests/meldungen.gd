extends SceneTree
## Prüft die Warteschlange der Meldungen ohne Bild: godot --headless --path . -s tests/meldungen.gd
const Messages = preload("res://scripts/messages.gd")
var bad := 0

func check(name: String, ok: bool) -> void:
	print(("ok      " if ok else "FEHLER  ") + name)
	if not ok: bad += 1

## Zeigt immer die ersten n, wie die Anzeige es tut. Ergebnis: Text -> [erstes Erscheinen, Sekunden sichtbar]
func play(m, n: int) -> Dictionary:
	var seen := {}
	var t := 0.0
	while not m.list.is_empty() and t < 100.0:
		var o: Array = m.ordered()
		for i in o.size():
			o[i]["visible"] = i < n
			if i < n:
				if not seen.has(o[i]["text"]): seen[o[i]["text"]] = [t, 0.0]
				seen[o[i]["text"]][1] += 0.05
		m.step(0.05); t += 0.05
	seen["ende"] = t
	return seen

func _init() -> void:
	var m := Messages.new()
	for s in ["Erster im Weltraum erfüllt!  +270 €", "Erster Orbit erfüllt!  +750 €", "Spieler 1 schafft Heil zurück: +80 €", "Spieler 1 schafft Funksatellit: +370 €", "Schrottsammler: jetzt sicher landen!", "Rundflug: jetzt sicher landen!", "Entdeckung: Erdnaher Weltraum  +15 Wissen"]:
		m.add(s, 6.0)
	check("zusammengefasst auf 5", m.list.size() == 5)
	check("Der andere zuletzt", m.ordered()[-1]["text"].begins_with("Spieler 1 schafft Heil zurück: +80 € und Funksatellit: +370 €"))
	var r := play(m, 2)
	print(r)
	check("alle gesehen", r.size() == 6)
	check("jede mindestens 3,5 s", r.keys().all(func(k): return k == "ende" or r[k][1] >= 3.5))
	check("Schlange in 20 s leer", r["ende"] < 20.0)
	m.add("Spieler 2 schafft X", 6.0); m.add("Eigenes erfüllt!", 6.0); m.add("Ziel: Mond", 5.0, Messages.ANTWORT); m.add("Ziel: Wrack", 5.0, Messages.ANTWORT)
	check("Antwort zuerst, ersetzt die alte", m.ordered().map(func(o): return o["text"]) == ["Ziel: Wrack", "Eigenes erfüllt!", "Spieler 2 schafft X"])
	m.list.clear(); m.add("Spieler 2 schafft X", 6.0); m.list[0]["left"] = 2.0; m.add("Spieler 2 schafft Y", 6.0)
	check("Gelesenes wird nicht wiederholt", m.list.size() == 1 and m.list[0]["text"] == "Spieler 2 schafft Y")
	print("Fehler: ", bad); quit(1 if bad else 0)
