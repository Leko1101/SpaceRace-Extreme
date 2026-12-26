extends RefCounted
## Texte zum Countdown: wann das Sternenschiff startet, wie weit es kommt und was noch fehlt. Reine Logik, ohne Zeichnen,
## damit die Werkstatt und der Wochenbericht dieselben Worte benutzen. Alles ist leer, solange es das Schiff nicht gibt.

const Parts = preload("res://scripts/parts.gd")
const Starship = preload("res://scripts/projects/starship.gd")
const Goods = preload("res://scripts/goods.gd")

## Stufe -> wie weit das Schiff kommt, und kurz, wofür noch etwas fehlt.
const REACH := {1: "zum Rand des Sonnensystems", 2: "zum nächsten Stern", 3: "quer durch die Galaxis"}
const AIM := {2: "den nächsten Stern", 3: "die Galaxis"}


## Läuft der Countdown? Nur mit eingeschaltetem Schiff und bis zu seinem Start.
static func running(c) -> bool:
	return Parts.playable.get("starship", false) and not c.over and c.team.projects["starship"].departed.is_empty()


## Ab jetzt zählt, was am Schiff noch fehlt.
static func near(c) -> bool:
	return running(c) and c.week >= Starship.OPENS


## Der Zustand des Schiffs aus starship.gd, {} solange er noch nicht zählt oder die Richtung fehlt.
static func state(c) -> Dictionary:
	return c.team.projects["starship"].status(c) if near(c) and c.team.projects["starship"].kind != "" else {}


## Wie viele Wochen nach dieser noch kommen, gezählt wie oben rechts in der Besprechung.
static func left(c) -> String:
	var n: int = c.weeks_left()
	return "Noch %d Wochen" % n if n > 1 else ("Noch eine Woche" if n == 1 else "Letzte Woche")


## Der Countdown in einer Zeile, vom ausführlichsten Text zum kürzesten. Wer zeichnet, nimmt den ersten, der passt. now ist state().
static func lines(c, now: Dictionary) -> Array[String]:
	if not running(c):
		return []
	var after := "nach Woche %d" % c.WEEKS
	if not near(c):
		return ["Sternenschiff startet " + after, "Abflug " + after]
	var out: Array[String] = ["Sternenschiff startet %s. %s!" % [after, left(c)], left(c) + "!"]
	if not now.is_empty():
		out.push_front("%s, dann fliegt das Schiff %s" % [left(c), REACH[now["stage"]]])
	return out


## Was bis zum nächstbesseren Ende fehlt, in einer Zeile. Leer vor Woche OPENS.
static func missing(c, now: Dictionary) -> String:
	if not near(c):
		return ""
	if now.is_empty():
		return "Am Montag wählt ihr die Richtung für euer Sternenschiff." if c.weeks_left() > 0 else ""
	if now["next"] == 0:
		return "Euer Sternenschiff hat alles für die Reise quer durch die Galaxis."
	var list: Array = []
	for p in now["parts"].values():
		if p["value"] < p["need"]:
			list.append("%s %d/%d" % [p["name"], p["value"], p["need"]])
	var goods := Goods.KEYS.filter(func(g: String) -> bool: return now["supplies"][g] < now["supply_need"])
	if not goods.is_empty():
		list.append(Goods.LIST[goods[0]]["name"] if goods.size() == 1 else "Waren")
	return "Für %s fehlt: %s" % [AIM[now["next"]], ", ".join(list)]
