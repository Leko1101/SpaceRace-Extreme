extends RefCounted
## Meldungen eines Spielers. Im Flug und im Hangar läuft die Zeit nur für sichtbare Meldungen, der Rest wartet und rückt nach.
## Zuerst kommen Antworten auf einen Tastendruck, dann eigene Erfolge und Hinweise, zuletzt, was der andere geschafft hat.

enum { ANTWORT, EIGEN, PARTNER }

const HURRY := 1.5                  # wartet noch etwas, laufen die sichtbaren so viel schneller ab
const LAND := ": jetzt sicher landen!"
const MAX_HANGAR := 4

var list: Array = []                # {text, left, rank, count, visible, kind, names, tone}, in der Reihenfolge des Eintreffens


## tone: haken, warnung, kreuz oder leer, bestimmt im Hangar das Zeichen. queue = false: alle laufen sofort ab, die älteste macht Platz.
func add(text: String, secs: float, rank := EIGEN, queue := true, tone := "") -> void:
	var m := {"text": text, "left": secs, "rank": rank, "count": 1, "visible": false, "kind": "", "names": [], "tone": tone}
	if not queue:
		list.append(m)
		if list.size() > MAX_HANGAR:
			list.pop_front()
		return
	if rank == EIGEN:
		m["rank"] = rank_of(text)
	if rank == ANTWORT:
		list = list.filter(func(o: Dictionary) -> bool: return o["rank"] != ANTWORT)
	_sort_in(m)
	for o in list:
		if o["text"] == text and m["kind"] == "":
			o["count"] += 1
			o["left"] = maxf(o["left"], secs)
			return
		if m["kind"] != "" and o["kind"] == m["kind"]:
			if o["left"] < secs * 0.5:
				list.erase(o)   # schon gelesen, nicht noch einmal aufzählen
				break
			if not m["names"][0] in o["names"]:
				o["names"].append(m["names"][0])
			o["text"] = _joined(o)
			o["left"] = secs
			return
	list.append(m)


static func rank_of(text: String) -> int:
	return PARTNER if text.begins_with("Spieler ") else EIGEN


## Erkennt Meldungen, die sich zusammenfassen lassen: Landehinweise und Erfolge des anderen.
func _sort_in(m: Dictionary) -> void:
	var text: String = m["text"]
	if text.ends_with(LAND):
		m["kind"] = "landen"
		m["names"] = [text.trim_suffix(LAND)]
	elif " schafft " in text:
		var parts := text.split(" schafft ")
		m["kind"] = parts[0]
		m["names"] = [parts[1]]


func _joined(m: Dictionary) -> String:
	var names: Array = m["names"]
	var s: String = names[0]
	if names.size() > 3:
		s = "%s, %s und %d weitere" % [names[0], names[1], names.size() - 2]
	elif names.size() > 1:
		s = ", ".join(names.slice(0, -1)) + " und " + names[-1]
	if m["kind"] == "landen":
		return s + LAND
	return "%s schafft %s" % [m["kind"], s]


## Reihenfolge für die Anzeige, das Wichtigste zuerst.
func ordered() -> Array:
	var out: Array = []
	for rank in [ANTWORT, EIGEN, PARTNER]:
		out += list.filter(func(m: Dictionary) -> bool: return m["rank"] == rank)
	return out


func step(delta: float, queue := true) -> void:
	var waiting := queue and list.any(func(m: Dictionary) -> bool: return not m["visible"])
	for m in list:
		if m["visible"] or not queue:
			m["left"] -= delta * (HURRY if waiting else 1.0)
	list = list.filter(func(m: Dictionary) -> bool: return m["left"] > 0.0)


## Nach dem Flug sind Antworten und Landehinweise überholt.
func end_flight() -> void:
	list = list.filter(func(m: Dictionary) -> bool: return m["rank"] != ANTWORT and m["kind"] != "landen")


static func label(m: Dictionary) -> String:
	return m["text"] + (" (%d×)" % m["count"] if m["count"] > 1 else "")
