extends RefCounted
## Meldungen eines Spielers. Im Flug und im Hangar läuft die Zeit nur für sichtbare Meldungen, der Rest wartet und rückt nach.
## Zuerst kommen Antworten auf einen Tastendruck, dann eigene Erfolge und Hinweise, zuletzt Meldungen über den Rivalen.

enum { ANTWORT, EIGEN, RIVALE }

const HURRY := 1.5                  # wartet noch etwas, laufen die sichtbaren so viel schneller ab
const LAND := ": jetzt sicher landen!"
const BONUS := ". Diese Woche gibt es für dich noch den vollen Bonus!"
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


## Der Rivale auf dem Mond ist kein Klatsch, sondern dringend.
static func rank_of(text: String) -> int:
	if "auf dem Mond" in text or "früheren Tag gelandet" in text:
		return EIGEN
	return RIVALE if text.begins_with("Spieler ") or text.begins_with("Duell: Spieler ") else EIGEN


## Erkennt Meldungen, die sich zusammenfassen lassen: Landehinweise und Meilensteine des Rivalen.
func _sort_in(m: Dictionary) -> void:
	var text: String = m["text"]
	if text.ends_with(LAND):
		m["kind"] = "landen"
		m["names"] = [text.trim_suffix(LAND)]
	elif " hat den Meilenstein " in text:
		var parts := text.split(" hat den Meilenstein ")
		m["kind"] = parts[0] + ("+" if text.ends_with(BONUS) else "")
		m["names"] = [parts[1].trim_suffix(BONUS)]


func _joined(m: Dictionary) -> String:
	var names: Array = m["names"]
	var s: String = names[0]
	if names.size() > 3:
		s = "%s, %s und %d weitere" % [names[0], names[1], names.size() - 2]
	elif names.size() > 1:
		s = ", ".join(names.slice(0, -1)) + " und " + names[-1]
	if m["kind"] == "landen":
		return s + LAND
	return "%s hat %s %s%s" % [m["kind"].trim_suffix("+"), "die Meilensteine" if names.size() > 1 else "den Meilenstein", s, BONUS if m["kind"].ends_with("+") else ""]


## Reihenfolge für die Anzeige, das Wichtigste zuerst.
func ordered() -> Array:
	var out: Array = []
	for rank in [ANTWORT, EIGEN, RIVALE]:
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
