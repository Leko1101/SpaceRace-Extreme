extends "res://scripts/projects/project.gd"
## Das Luxushotel: ein drehender Ring, den Gäste mit bis zu fünf Sternen bewerten. Mehr Sterne heißt mehr Geld je Woche.
##
## Der Bauplatz ist der Ring, aufgeschnitten und flach hingelegt: Linker und rechter Rand sind Nachbarn. Unten ist außen, dorthin
## zieht die Fliehkraft. Die oberste Reihe liegt an der Nabe, dort ist man schwerelos.
##
## Statt des Stroms zählt die Aussicht (power): Zimmer, Sternenbar und Docks brauchen freien Weg nach außen. Nachbarn und Gleichgewicht
## gelten wie überall, nur eben rundherum: Gewicht gleicht aus, was gegenüber liegt.
##
## Die fünf Sterne stehen in measure()["liste"], jeder mit Begründung, siehe _star(). Abzüge für alle zusammen in measure()["abzug"].

const Guests = preload("res://scripts/projects/hotel_guests.gd")

const PLAYABLE := true

const AROUND := 6                   # Spalten, einmal rund um den Ring. Gegenüber liegt immer drei Spalten weiter
const DEEP := 4                     # Reihen von der Nabe nach außen
const LOBBY := Vector2i(3, 1)       # Feld des Empfangs
const HUB := 10.0                   # so weit ist die oberste Reihe innen von der Mitte weg, in Metern

const RING_SPIN := 2.0              # so schnell dreht der Ring, in Grad je Sekunde
const SLOW_SPIN := 0.8              # und so schnell, wenn ihn jemand zum Andocken gebremst hat
const TILT := 30.0                  # so viel Grad taumelt er, wenn alles Gewicht auf einer Seite liegt
const STEADY := 3.0                 # bis hier merkt es kein Gast
const SHAKY := 7.5                  # bis hier gibt es noch den halben Stern
const TILT_TIME := 12.0             # so lange dauert einmal hin und her, in Sekunden

const ROOMS := 2                    # ab so vielen Zimmern sind Aussicht und Ruhe einen ganzen Stern wert
const STAFF := 2                    # so viele Plätze im Empfang sind für eure Leute
const STAR_PAY := 20                # € je Gast, Stern und Woche
const GENTLE := 0.8                 # ab diesem Komfort ist die Anreise den halben Stern wert, siehe Mission.comfort()
const LUXURY_WEEKS := 4             # so lange schmückt ein Schmuck das Hotel
const SHIP_MONEY := 500             # € fürs Sternenschiff je Stern

const TYPES := {
	"kern": {"name": "Empfang", "mass": 0.8, "cost": 0, "need": 0, "desc": "Hier kommen die Gäste an: 1 Dock und 2 Plätze für eure Leute. Hält Module rundherum zusammen."},
	"wohnen": {"name": "Zimmer", "mass": 0.6, "cost": 200, "need": 0, "desc": "2 Betten, mit Garten daneben 3, neben Lärm nur 1. Will freie Sicht nach außen und Ruhe."},
	"garten": {"name": "Garten", "mass": 0.6, "cost": 170, "need": 0, "job": true, "geld": 60, "desc": "60 € je Woche. Zimmer daneben bekommen ein Bett mehr. Arbeitet hier jemand, gibt es Sternenwein."},
	"kueche": {"name": "Küche", "mass": 0.7, "cost": 200, "need": 0, "job": true, "geld": 140, "desc": "140 € je Woche. Laut: stört Zimmer daneben."},
	"dock": {"name": "Dock", "mass": 0.5, "cost": 150, "need": 0, "desc": "Platz für eine Frachtlinie. Braucht freien Weg nach außen. Laut."},
	"technik": {"name": "Technik", "mass": 1.2, "cost": 100, "need": 0, "desc": "Billig und schwer: ein Gegengewicht, damit der Ring nicht taumelt. Laut."},
	"bar": {"name": "Sternenbar", "mass": 0.6, "cost": 280, "need": 0, "job": true, "geld": 100, "desc": "Etwas Besonderes, wenn sie freie Sicht nach außen hat. 100 € je Woche."},
	"tanzsaal": {"name": "Tanzsaal", "mass": 0.9, "cost": 300, "need": 0, "job": true, "geld": 120, "desc": "Etwas Besonderes, überall im Ring. 120 € je Woche. Laut."},
	"kurbad": {"name": "Schwebebad", "mass": 0.9, "cost": 380, "need": 0, "job": true, "wissen": 30, "only": "forschung", "desc": "30 Wissen je Woche, aber nur schwerelos in der obersten Reihe, sonst die Hälfte. Nur beim Projekt Forschung."},
	"anleger": {"name": "Anleger", "mass": 1.0, "cost": 380, "need": 0, "job": true, "geld": 260, "only": "industrie", "desc": "Kreuzfahrten um den Mond: 260 € je Woche und 1 Dock mit freiem Weg nach außen. Laut. Nur beim Projekt Industrie."},
	"kugelpool": {"name": "Kugelpool", "mass": 1.2, "cost": 380, "need": 0, "job": true, "geld": 160, "only": "menschen", "desc": "Eine schwebende Wasserkugel. Etwas Besonderes, leise und schwer. 160 € je Woche. Nur beim Projekt Menschen."},
}
const ORDER: Array[String] = ["wohnen", "garten", "kueche", "dock", "technik", "bar", "tanzsaal", "kurbad", "anleger", "kugelpool"]
const LOUD := ["dock", "kueche", "technik", "tanzsaal", "anleger"]
const PORTS := ["kern", "dock", "anleger"]                # hier legen Schiffe an
const ATTRACTIONS := ["bar", "tanzsaal", "kugelpool"]     # etwas Besonderes

## stars = so viele Sterne verlangt die Richtung, siehe goal().
const PROJECTS := {
	"forschung": {"name": "Forschung", "title": "Kurklinik", "special": "kurbad", "goal": {"platz": 8, "wissen": 60}, "extra": {}, "stars": 3.5,
		"desc": "Gesund werden, wo nichts mehr drückt: ein Schwebebad an der Nabe.", "reward": "Zum Abschluss: 80 Wissen, und die günstigste offene Teileforschung geschenkt", "pay": {"wissen": 80, "teil": true}},
	"industrie": {"name": "Industrie", "title": "Kreuzfahrthafen", "special": "anleger", "goal": {"docks": 3, "geld": 1100}, "extra": {}, "stars": 3.5,
		"desc": "Von hier starten Rundfahrten um den Mond.", "reward": "Zum Abschluss: 2500 €", "pay": {"geld": 2500}},
	"menschen": {"name": "Menschen", "title": "Ferienort", "special": "kugelpool", "goal": {"platz": 14}, "extra": {}, "stars": 3.5,
		"desc": "Ferien mit Garten und Kugelpool, für viele Gäste.", "reward": "Zum Abschluss: noch jemand für eure Besatzung und 800 €", "pay": {"geld": 800, "leute": 1}},
}

## Der berühmte Gast, wenn das Projekt halb fertig ist. Früh in der Runde lohnen sich eher die Stammgäste, spät eher der Star.
const STAR_GUEST := {
	"ganz": {"title": "Das ganze Hotel vermieten", "desc": "Der Star will zwei Wochen lang allein sein. Alle anderen Gäste müssen gehen.", "gain": "Viel Geld sofort", "cost": "Zwei Wochen keine Einnahmen, und ein halber Stern weniger, bis das Projekt fertig ist"},
	"stamm": {"title": "Die Stammgäste behalten", "desc": "Der Star reist wieder ab. Das spricht sich herum: Hier ist jeder Gast gleich wichtig.", "gain": "Für den Rest der Runde 30 % mehr Einnahmen aus dem Hotel, jede Woche", "cost": "Das Geld vom Star bekommt ihr nicht"},
}
const HALF := 3                     # so viele Module nach dem Empfang gilt das Projekt als halb fertig
const RENT := 500                   # so viel legt der Star auf eure Einnahmen drauf
const RENT_WEEK := 250              # und so viel je Woche, die noch kommt, siehe rent()
const RENT_WEEKS := 2               # so lange zahlt sonst niemand
const GRUDGE := 0.5                 # so viele Sterne kosten die verärgerten Gäste
const REGULARS := 1.3               # so viel mehr bringen zufriedene Stammgäste

## Was beim Andocken schiefgehen kann, siehe trouble(). Es kostet bis Sonntag Sterne, jedes davon nur einmal je Woche.
const TROUBLE := {
	"grob": {"stars": 0.5, "text": "Grob angedockt: Den Gästen ist der Wein vom Tisch gefallen"},
	"gebremst": {"stars": 0.5, "text": "Der Ring ist gebremst: Bis Sonntag schwebt den Gästen das Essen vom Teller"},
}
## Schönes aus eigener Herstellung, siehe serve().
const LUXURY := {"schmuck": "Schmuck", "wein": "Sternenwein"}

var closed := 0                     # so viele Wochen ist das Hotel noch an den Star vermietet
var comfort := -1.0                 # so sanft kamen die letzten Gäste an, 0 bis 1. -1 = noch nie jemand mit euch
var troubles: Array = []            # Namen aus TROUBLE, bis zum Wochenende
var treats := {"schmuck": 0, "wein": 0}                   # so viele Wochen reicht es noch, die laufende zählt mit


func _init() -> void:
	setup("hotel", "Luxushotel", "h", TYPES, ORDER, LOUD, PROJECTS)
	cols = AROUND
	rows = DEEP
	basics = ""
	dilemma = STAR_GUEST
	dilemma_news = "Ein berühmter Gast fragt nach eurem Luxushotel. Am Montag sprecht ihr darüber."


## Der Empfang hängt schon im Orbit, alles andere bringt ihr hin.
func start(c, what: String, who: int) -> void:
	super.start(c, what, who)
	modules = [{"uid": "h0", "type": "kern", "x": LOBBY.x, "y": LOBBY.y, "name": "Empfang", "color": 0, "state": "gebaut", "by": -1, "side": -1, "again": false}]


# --- Der Streifen ------------------------------------------------------------------------

func core() -> Vector2i:
	return LOBBY


## Dasselbe Feld, nachdem man links oder rechts über den Rand gegangen ist.
func wrap_cell(c: Vector2i) -> Vector2i:
	return Vector2i(posmod(c.x, cols), c.y)


## Links und rechts geht es rundherum.
func walk(c: Vector2i, d: Vector2i) -> Vector2i:
	return Vector2i(posmod(c.x + d.x, cols), clampi(c.y + d.y, 0, rows - 1))


func shared_edges(list: Array, m: Dictionary) -> Array:
	return [Vector2i.RIGHT, Vector2i.DOWN].map(func(d: Vector2i) -> Array: return [d, find_at(list, wrap_cell(cell(m) + d))]).filter(func(e: Array) -> bool: return not e[1].is_empty())


## Die Felder rund um dieses, auch über den Rand hinweg. Über der obersten und unter der untersten Reihe ist keins.
func beside(c: Vector2i) -> Array:
	return DIRS.map(func(d: Vector2i) -> Vector2i: return wrap_cell(c + d)).filter(inside)


func around(list: Array, m: Dictionary) -> Array:
	return beside(cell(m)).map(func(c: Vector2i) -> Dictionary: return find_at(list, c)).filter(func(o: Dictionary) -> bool: return not o.is_empty())


func connected(list: Array) -> bool:
	var open: Array = [core()]
	var seen := {core(): true}
	while not open.is_empty():
		for c in beside(open.pop_back()):
			if not seen.has(c) and not find_at(list, c).is_empty():
				seen[c] = true
				open.append(c)
	return seen.size() == list.size()


## Steht weiter außen in dieser Spalte nichts mehr?
func open_out(list: Array, c: Vector2i) -> bool:
	return not list.any(func(m: Dictionary) -> bool: return m["x"] == c.x and m["y"] > c.y)


func place_problem(uid: String, c: Vector2i) -> String:
	if is_core(uid):
		return "Der Empfang bleibt, wo er ist"
	if not inside(c):
		return "Außerhalb des Bauplatzes"
	var there := at(c)
	if not there.is_empty() and there["uid"] != uid:
		return "Hier steht schon etwas"
	var moved := {"uid": "neu", "state": "plan"}.merged(find(uid), true)
	moved["x"] = c.x
	moved["y"] = c.y
	var others := func(m: Dictionary) -> bool: return m["uid"] != uid
	if around(modules.filter(others), moved).is_empty():
		return "Module müssen aneinander hängen"
	if not connected(modules.filter(others) + [moved]):
		return "Dann hinge ein Teil des Hotels lose im All"
	if moved["state"] == "gebaut" and not connected(built().filter(others) + [moved]):
		return "Hier hätte es keinen Halt an fertigen Modulen"
	return ""


# --- Der Ring im All: Meter um die Mitte, y nach oben. angle_at() sagt, wie er gerade steht -------------------

## Richtung einer Spalte im Bogenmaß. Der Empfang liegt unten, rechts im Streifen ist auch dort rechts.
func column_angle(x: int) -> float:
	return -PI / 2.0 + TAU * (x - LOBBY.x) / cols


## Mitte einer Reihe, von der Mitte des Rings aus.
func row_radius(y: int) -> float:
	return HUB + (y + 0.5) * CELL


## Mitte eines Feldes. Steht für spot(), das mit einem geraden Raster rechnet.
func ring_spot(c: Vector2i) -> Vector2:
	return Vector2.from_angle(column_angle(c.x)) * row_radius(c.y)


## Module kommen von außen, denn in den Ring hinein führt kein Weg.
func approaches(uid: String) -> Array:
	var m := find(uid)
	if m.is_empty():
		return []
	var fixed := built().filter(func(o: Dictionary) -> bool: return o["uid"] != uid)
	return [] if around(fixed, m).is_empty() or not open_out(fixed, cell(m)) else [1]


## Wie im Grundgerüst, dazu angles: So steht jeder Kasten aus boxes im Ring, im Bogenmaß.
func berth(uid: String) -> Dictionary:
	if approach(uid) < 0:
		return {}
	var out := Vector2.from_angle(column_angle(find(uid)["x"]))
	return {"uid": uid, "port": ring_spot(cell(find(uid))) - out * CELL * 0.5, "normal": out}.merged(_walls())


## Alle fertigen Docks mit freiem Weg nach außen, das am Empfang zuerst. Einträge wie von berth(), port ist die äußere Kante.
## Leer heißt: Alle sind zugebaut.
func docks() -> Array:
	var fixed := built()
	return fixed.filter(func(m: Dictionary) -> bool: return m["type"] in PORTS and open_out(fixed, cell(m))).map(func(m: Dictionary) -> Dictionary:
		var out := Vector2.from_angle(column_angle(m["x"]))
		return {"uid": m["uid"], "port": ring_spot(cell(m)) + out * CELL * 0.5, "normal": out}.merged(_walls()))


func _walls() -> Dictionary:
	var fixed := built()
	return {"spin": spin(), "phase": phase, "boxes": fixed.map(func(m: Dictionary) -> Vector2: return ring_spot(cell(m))),
		"angles": fixed.map(func(m: Dictionary) -> float: return column_angle(m["x"]))}


## So weit kippt der fertige Ring beim Taumeln, in Grad. 0 heißt: Er läuft rund.
func wobble() -> float:
	return measure(built())["taumeln"]


## Schieflage zu einer Weltzeit im Bogenmaß, für die Anzeige und den Anflug.
func tilt_at(time: float) -> float:
	return deg_to_rad(wobble()) * sin(TAU * fmod(time, TILT_TIME) / TILT_TIME)


# --- Was ein Grundriss leistet ---------------------------------------------------------------

## Dazu kommen: gaeste, sterne (0 bis 5, halbe zählen), liste (die fünf Sterne), abzug (was allen zusammen schadet), taumeln (Grad)
## und aussicht (Modul -> hat es freie Sicht nach außen?).
func measure(list: Array, staff := {}, crew = {}) -> Dictionary:
	var out := super.measure(list, staff, crew)
	out["gaeste"] = maxi(0, out["platz"] - maxi(STAFF, staff.size()))
	out["liste"] = [_view_star(list, out), _calm_star(list, out), _ring_star(list, out), _special_star(list, out), _travel_star(list)]
	out["abzug"] = _deductions(list)
	var sum := 0.0
	for s in out["liste"]:
		sum += s["wert"]
	for a in out["abzug"]:
		sum -= a["wert"]
	out["sterne"] = 0.0 if list.is_empty() else clampf(sum, 0.0, 5.0)
	out["geld"] = roundi((out["geld"] + out["gaeste"] * out["sterne"] * STAR_PAY) * (REGULARS if dilemma_state == "stamm" else 1.0))
	return out


## Erste Regel, hier die Aussicht statt des Stroms: Was weiter außen steht, verstellt die Sicht.
func power(list: Array, _staff: Dictionary, _crew, out: Dictionary) -> void:
	out["aussicht"] = {}
	for m in list:
		var free := open_out(list, cell(m))
		out["aussicht"][m["uid"]] = free
		if free:
			continue
		if m["type"] in ["wohnen", "bar"]:
			out["notes"][m["uid"]] = ["Keine Aussicht: Weiter außen steht etwas davor"]
		elif m["type"] in PORTS:
			out["notes"][m["uid"]] = ["Dock zugebaut: Weiter außen steht etwas davor"]


## Zweite Regel wie überall. Dazu merkt sie sich, wer Lärm macht: laerm = Zimmer -> Name des lauten Nachbarn.
func yields(list: Array, staff: Dictionary, crew, out: Dictionary) -> void:
	super.yields(list, staff, crew, out)
	var snorer := "" if crew is Dictionary else room_of(list, staff, "emeka")
	out["laerm"] = {}
	for m in list:
		var uid: String = m["uid"]
		if m["type"] == "anleger":
			out["docks"] += 1
		if m["type"] in PORTS and not out["aussicht"][uid]:
			out["docks"] -= 1
		if m["type"] == "kurbad" and m["y"] > 0:
			out["wissen"] -= types["kurbad"]["wissen"] * out["yield"][uid] * 0.5
			out["yield"][uid] *= 0.5
			out["notes"][uid].append("Nicht schwerelos: nur in der obersten Reihe wirkt es ganz")
		if m["type"] == "wohnen":
			for o in around(list, m):
				if o["type"] in loud or o["uid"] == snorer:
					out["laerm"][uid] = "Emeka schnarcht" if o["uid"] == snorer else o["name"]


## Dritte Regel: Der Ring dreht immer gleich schnell. Ist eine Seite schwerer als die gegenüber, taumelt er dabei.
func balance(list: Array, out: Dictionary) -> void:
	var weight := 0.0
	var pull := Vector2.ZERO
	for m in list:
		var mass: float = types[m["type"]]["mass"]
		weight += mass
		pull += Vector2.from_angle(column_angle(m["x"])) * mass
	out["off"] = pull / maxf(weight, 0.1)
	out["taumeln"] = snappedf(out["off"].length() * TILT, 0.1)
	out["spin"] = 0.0 if list.is_empty() else (SLOW_SPIN if "gebremst" in troubles else RING_SPIN)


# --- Die Sterne ------------------------------------------------------------------------------

## Ein Stern: key, name, wert (0, 0.5 oder 1), grund (ein Satz, warum) und fehlt, je fehlendem halbem Stern ein Eintrag
## {"uid", "text"} mit dem Modul, das ihn kostet. Fehlt etwas ganz, steht dort der Empfang. faults sind [Modul, Text], das Schlimmste zuerst.
func _star(key_name: String, title: String, value: float, why: String, faults: Array) -> Dictionary:
	var missing: Array = []
	for i in roundi((1.0 - value) * 2.0):
		var f: Array = faults[mini(i, faults.size() - 1)]
		missing.append({"uid": f[0], "text": f[1]})
	return {"key": key_name, "name": title, "wert": value, "grund": why, "fehlt": missing}


func _lobby(list: Array) -> String:
	for m in list:
		if m["type"] == "kern":
			return m["uid"]
	return ""


## Aussicht und Ruhe zählen Zimmer: alle gut = ganzer Stern, mindestens die Hälfte = halber. bad = [Zimmer, was dort stört].
func _room_star(list: Array, key_name: String, title: String, bad: Array, fine: String) -> Dictionary:
	var rooms := list.filter(func(m: Dictionary) -> bool: return m["type"] == "wohnen").size()
	if rooms == 0:
		return _star(key_name, title, 0.0, "Es gibt noch kein Zimmer", [[_lobby(list), "Es fehlen Zimmer"]])
	var value := 1.0 if bad.is_empty() else (0.5 if bad.size() * 2 <= rooms else 0.0)
	var why := fine % [rooms - bad.size(), rooms]
	if rooms < ROOMS and bad.is_empty():
		return _star(key_name, title, 0.5, "Ein einzelnes Zimmer ist noch kein Hotel", [[_lobby(list), "Es fehlt ein zweites Zimmer"]])
	return _star(key_name, title, value, why, bad)


func _view_star(list: Array, out: Dictionary) -> Dictionary:
	var bad: Array = []
	for m in list:
		if m["type"] == "wohnen" and not out["aussicht"][m["uid"]]:
			bad.append([m["uid"], "%s ohne Aussicht: %s steht davor" % [m["name"], _blocker(list, m)["name"]]])
	return _room_star(list, "aussicht", "Aussicht", bad, "Freie Sicht auf Erde, Mond und Sterne: %d von %d Zimmern")


## Das nächste Modul weiter außen in derselben Spalte.
func _blocker(list: Array, m: Dictionary) -> Dictionary:
	for y in range(m["y"] + 1, rows):
		var o := find_at(list, Vector2i(m["x"], y))
		if not o.is_empty():
			return o
	return {}


func _calm_star(list: Array, out: Dictionary) -> Dictionary:
	var bad: Array = []
	for m in list:
		if out["laerm"].has(m["uid"]):
			bad.append([m["uid"], "%s ist laut, nebenan: %s" % [m["name"], out["laerm"][m["uid"]]]])
	return _room_star(list, "ruhe", "Ruhe", bad, "Hier schläft man gut: %d von %d Zimmern")


func _ring_star(list: Array, out: Dictionary) -> Dictionary:
	var tilt: float = out["taumeln"]
	if list.is_empty() or tilt <= STEADY:
		return _star("schwerkraft", "Schwerkraft", 1.0 if not list.is_empty() else 0.0, "Der Ring läuft rund, alles bleibt auf dem Tisch" if not list.is_empty() else "Es gibt noch keinen Ring", [["", "Es fehlt der Ring"]])
	var heavy: Dictionary = list[0]
	var most := -INF
	for m in list:
		var pull: float = Vector2.from_angle(column_angle(m["x"])).dot(out["off"]) * types[m["type"]]["mass"]
		if pull > most:
			most = pull
			heavy = m
	var text := "%s zieht den Ring auf seine Seite, gegenüber fehlt Gewicht" % heavy["name"]
	out["notes"][heavy["uid"]].append("Der Ring taumelt: Gegenüber fehlt Gewicht")
	return _star("schwerkraft", "Schwerkraft", 0.5 if tilt <= SHAKY else 0.0, "Der Ring taumelt um %s Grad, bis %d merkt es niemand" % [number(tilt), int(STEADY)], [[heavy["uid"], text]])


## Ein halber Stern für etwas Besonderes, der andere für Schmuck oder Sternenwein aus eigener Herstellung.
func _special_star(list: Array, out: Dictionary) -> Dictionary:
	var good := ""
	var faults: Array = []
	for m in list:
		if m["type"] in ATTRACTIONS and (m["type"] != "bar" or out["aussicht"][m["uid"]]):
			good = m["name"]
		elif m["type"] == "bar":
			faults.append([m["uid"], "%s ohne Sterne: Weiter außen steht etwas davor" % m["name"]])
	if good != "":
		faults.clear()
	elif faults.is_empty():
		faults.append([_lobby(list), "Es fehlt etwas Besonderes, etwa eine Sternenbar oder ein Tanzsaal"])
	var fine := luxury()
	if fine == "":
		faults.append([_lobby(list), "Es fehlt Schmuck oder Sternenwein aus eigener Herstellung"])
	var got := [good, fine].filter(func(s: String) -> bool: return s != "")
	return _star("besonderes", "Etwas Besonderes", got.size() * 0.5, "Davon erzählen die Gäste zu Hause: %s" % " und ".join(got) if not got.is_empty() else "Hier gibt es nichts, was man nicht schon kennt", faults)


func _travel_star(list: Array) -> Dictionary:
	if comfort < 0.0:
		return _star("anreise", "Sanfte Anreise", 0.5, "Die Gäste kommen mit der Linie, das ist in Ordnung", [[_lobby(list), "Bringt selbst Gäste her, mit höchstens 4 g"]])
	if comfort >= 1.0:
		return _star("anreise", "Sanfte Anreise", 1.0, "Die letzten Gäste sind sanft angekommen", [])
	return _star("anreise", "Sanfte Anreise", 0.5 if comfort >= GENTLE else 0.0, "Den letzten Gästen war der Flug zu wild", [[_lobby(list), "Über 4 g wird den Gästen schlecht, fliegt die nächsten sanfter"]])


## Was vom Ergebnis abgeht: [{"key", "wert", "text", "uid"}]
func _deductions(list: Array) -> Array:
	var out: Array = troubles.map(func(t: String) -> Dictionary: return {"key": t, "wert": TROUBLE[t]["stars"], "text": TROUBLE[t]["text"], "uid": _lobby(list)})
	if dilemma_state == "ganz" and not project.is_empty():
		out.append({"key": "star", "wert": GRUDGE, "text": "Die Stammgäste sind verärgert, weil sie für den Star gehen mussten", "uid": _lobby(list)})
	return out


## Halbe Sterne und Grade mit Komma: 4 oder 4,5.
static func number(value: float) -> String:
	return ("%d" % int(value) if value == floorf(value) else "%.1f" % value).replace(".", ",")


# --- Was die Sterne von außen verändert ---------------------------------------------------------------

## Beim Andocken ging etwas schief, what ist ein Name aus TROUBLE. now ist die Weltzeit des Fluges, damit der Ring beim Bremsen nicht springt.
## Gibt die Meldung zurück, "" wenn es diese Woche schon zählt.
func trouble(c, what: String, now := -1.0) -> String:
	if what in troubles or modules.is_empty():
		return ""
	var time: float = now if now >= 0.0 else c.time
	var lie := angle_at(time)
	troubles.append(what)
	hold_turn(lie, time)
	c.log_events.append(["hotel_trouble", -1, {"what": what, "week": c.week}])
	return "%s. Diese Woche %s Sterne weniger." % [TROUBLE[what]["text"], number(TROUBLE[what]["stars"])]


## Gäste sind angekommen, how ist Mission.comfort(ship). Es zählt immer der letzte Flug.
func welcome(how: float) -> void:
	comfort = clampf(how, 0.0, 1.0)


## Ab jetzt gibt es Schmuck oder Sternenwein im Hotel, what ist ein Name aus LUXURY. Die laufende Woche zählt mit.
func serve(what: String, weeks: int) -> void:
	treats[what] = maxi(treats[what], weeks)


## Was es gerade Schönes gibt, "" für nichts.
func luxury() -> String:
	return " und ".join(LUXURY.keys().filter(func(k: String) -> bool: return treats[k] > 0).map(func(k: String) -> String: return LUXURY[k]))


## Schmückt das Hotel mit einem Schmuck aus eurem Lager. Leerer Text heißt: hat geklappt.
func decorate(c) -> String:
	if treats["wein"] > 0:
		return "Die Gäste haben schon Sternenwein"
	if treats["schmuck"] > 0:
		return "Das Hotel ist schon geschmückt"
	if c.team.goods["schmuck"] < 1:
		return "Ihr habt keinen Schmuck auf Lager"
	c.team.goods["schmuck"] -= 1
	serve("schmuck", LUXURY_WEEKS)
	return ""


# --- Projekt und Woche ---------------------------------------------------------------------

func star_goal(what: String) -> float:
	return projects[what]["stars"]


## Die Sterne gehören zu den Zielen.
func goal(what: String) -> Dictionary:
	return super.goal(what).merged({"sterne": star_goal(what)})


## Strom gibt es hier nicht. Pech beim Andocken geht am Sonntag vorbei und hält das Projekt nicht auf.
func checklist(list: Array) -> Array:
	if project.is_empty():
		return []
	var held := troubles
	troubles = []
	var out := super.checklist(list).filter(func(r: Array) -> bool: return not r[0] in ["strom", "sterne"])
	var have: float = measure(list)["sterne"]
	troubles = held
	var want := star_goal(project["kind"])
	return out + [["sterne", have, want, have >= want]]


func half() -> bool:
	return built().size() > HALF


## Ein berühmter Gast will das ganze Hotel. Der Abzug und die Stammgäste folgen aus dilemma_state.
func solve(c, choice: String) -> void:
	if choice == "ganz":
		c.team.add_money(rent(c))
		closed = RENT_WEEKS


## Was das Hotel nach dieser Antwort je Woche einbringt, so wie es steht und mit den Leuten, die dort arbeiten. "" = wie vorher.
func income(c, choice: String) -> int:
	var real := dilemma_state
	dilemma_state = choice
	var out: int = measure(built(), here(c.team.crew.staff(c.week)), c.team.crew)["geld"]
	dilemma_state = real
	return out


## Was der Star sofort zahlt. Je länger die Runde noch geht, desto mehr sind Stammgäste wert, also bietet auch er mehr.
func rent(c) -> int:
	var left: int = c.weeks_left() + 1
	return roundi((RENT_WEEKS * income(c, "") + RENT + RENT_WEEK * left) * minf(1.0, float(left) / RENT_WEEKS) / 50.0) * 50


func offers(c) -> Array:
	return [] if modules.is_empty() else Guests.offers(c, self)


func week(c, staff: Dictionary, lines_out: Array, made: Array) -> int:
	if modules.is_empty():
		return 0
	var out := measure(built(), here(staff), c.team.crew)
	if closed > 0:
		closed -= 1
		lines_out.append(["%s: an den Star vermietet" % name, 0])
	elif out["geld"] > 0:
		lines_out.append([name, out["geld"]])
	made.append(["Sterne für euer Hotel", "%s von 5" % number(out["sterne"])])
	_new_week(c)
	freight(c, lines_out)
	check_dilemma(c)
	return out["wissen"]


## Ärger ist am Montag vergessen, der Ring dreht wieder normal, Schmuck und Wein werden weniger.
func _new_week(c) -> void:
	var lie := angle_at(c.time)
	troubles = []
	hold_turn(lie, c.time)
	for k in treats:
		treats[k] = maxi(0, treats[k] - 1)


func summary() -> Array:
	var out := super.summary()
	if not out.is_empty():
		out[0] += ", %s Sterne" % number(measure(built())["sterne"])
	return out


## Geld und Passagiere fürs Sternenschiff, mehr mit mehr Sternen. Fünf Sterne sind bei den Passagieren drei wert, das höchste, was ein Projekt gibt.
func ship_part(_c) -> Dictionary:
	if finished.is_empty():
		return {}
	var now := measure(built())
	return {"geld": int(now["sterne"] * SHIP_MONEY), "passagiere": seats(now["sterne"])}


static func seats(stars: float) -> int:
	return clampi(roundi(stars) - 2, 1, 3)


func to_dict() -> Dictionary:
	return super.to_dict().merged({"closed": closed, "comfort": comfort, "troubles": troubles, "treats": treats})


func from_dict(d: Dictionary) -> void:
	closed = int(d.get("closed", 0))
	comfort = float(d.get("comfort", -1.0))
	troubles = d.get("troubles", [])
	for k in treats:
		treats[k] = int(d.get("treats", {}).get(k, 0))
	super.from_dict(d)
