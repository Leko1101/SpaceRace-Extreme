extends "res://scripts/projects/project.gd"
## Das Sternenschiff: das letzte Projekt jeder Runde. Es startet am Ende von Woche 12, egal was fertig ist.
##
## Vier Teile hat das Schiff: Rumpf, Antrieb, Energie, Passagiere. Jedes hat eine Güte, eine ganze Zahl. Sie kommt aus:
## der einfachen Ausführung (1, die gibt es immer), Modulen (höchstens MODULES_MAX), dem besonderen Modul der Richtung (SPECIAL),
## Ladungen aus Waren (höchstens LOADS_MAX), fertigen Projekten über ship_part() (höchstens GIVEN_MAX) und bonus.
## Wie weit das Schiff kommt, steht in NEED: Jede Stufe verlangt von jedem Teil eine Güte und von jeder Ware etwas an Bord.
## Schief geht nichts, Stufe 1 schafft jedes Schiff.
##
## Es gelten die drei Regeln aus project.gd. Hier zählt nur ein Modul, das voll arbeitet: mit Strom, ohne Lärm, der Reaktor mit
## Platz zum Kühlen. Liegt der Schwerpunkt neben der Brücke, zieht der Antrieb schief und verliert eine Güte.
##
## Für Bildschirme und weitere Regeln: status() sagt alles über das Schiff, preview() rechnet eine Entscheidung vorher durch,
## equip() verlädt Waren, board() entscheidet, wer mitfliegt, depart() startet, add_bonus() ist für Zwickmühle und Startflug.

const Message = preload("res://scripts/projects/starship_message.gd")
const Goods = preload("res://scripts/goods.gd")

const PLAYABLE := true

const OPENS := 9                    # ab dieser Woche fragt die Besprechung nach der Richtung
const PARTS: Array[String] = ["rumpf", "antrieb", "energie", "passagiere"]
## module = Modulart, die dieses Teil verbessert. from = welches Zukunftsprojekt es liefert, nur für die Texte, project = sein Schlüssel in index.gd.
const PART_INFO := {
	"rumpf": {"name": "Rumpf", "module": "rumpf", "from": "die Raumwerft", "project": "shipyard"},
	"antrieb": {"name": "Antrieb", "module": "antrieb", "from": "die Marsstadt", "project": "mars"},
	"energie": {"name": "Energie", "module": "solar", "from": "der Sonnenschwarm", "project": "swarm"},
	"passagiere": {"name": "Passagiere", "module": "wohnen", "from": "das Luxushotel", "project": "hotel"},
}
const SIMPLE := 1                   # Güte der einfachen Ausführung
const MODULES_MAX := 2              # so viele Module je Teil zählen
const SPECIAL := 2                  # so viel bringt das besondere Modul der Richtung
const LOADS_MAX := 3                # so oft könnt ihr jedes Teil mit Waren verbessern
const GIVEN_MAX := 3                # so viel bringen fertige Projekte einem Teil höchstens
const MONEY_STEP := 2000            # so viel „geld“ aus ship_part() macht das schwächste Teil um eins besser
const MONEY_MAX := 3                # höchstens so oft
const TRADE := 2                    # so viele andere Waren ersetzen eine, die fehlt
const PARTS_PRICE := 4              # Bauteile für ein Modul statt Geld

## Güte, ab der ein Teil so heißt.
const LOOKS := [[6, "großartig"], [3, "gut"], [0, "einfach"]]

const TYPES := {
	"kern": {"name": "Brücke", "mass": 1.5, "cost": 0, "need": 0, "desc": "Mitte des Schiffs: 2 Strom. Alles andere hängt daran."},
	"rumpf": {"name": "Rumpfstück", "mass": 1.0, "cost": 800, "need": 0, "desc": "Rumpf +1, die ersten zwei zählen."},
	"antrieb": {"name": "Triebwerk", "mass": 1.0, "cost": 800, "need": 3, "desc": "Antrieb +1, die ersten zwei zählen. Laut: stört Kabinen daneben."},
	"solar": {"name": "Reaktor", "mass": 0.8, "cost": 800, "need": 0, "desc": "Energie +1, die ersten zwei zählen. Wird heiß: 2 Strom je freiem Feld daneben, höchstens 4. Zählt nur mit zwei freien Feldern."},
	"wohnen": {"name": "Kabinen", "mass": 0.6, "cost": 800, "need": 1, "desc": "Passagiere +1, die ersten zwei zählen. Nur, wenn es daneben ruhig ist."},
	"denker": {"name": "Bordgehirn", "mass": 0.8, "cost": 1200, "need": 2, "part": "antrieb", "only": "forschung", "desc": "Antrieb +2: Eine künstliche Intelligenz steuert auf den Meter genau. Nur beim Projekt Forschung."},
	"werft": {"name": "Bordwerft", "mass": 0.8, "cost": 1200, "need": 2, "part": "rumpf", "only": "industrie", "desc": "Rumpf +2: Sie baut unterwegs weiter. Laut. Nur beim Projekt Industrie."},
	"arche": {"name": "Waldkuppel", "mass": 0.8, "cost": 1200, "need": 2, "part": "passagiere", "only": "menschen", "desc": "Passagiere +2: Hier wachsen Bäume und Kinder. Nur beim Projekt Menschen."},
}
const ORDER: Array[String] = ["rumpf", "antrieb", "solar", "wohnen", "denker", "werft", "arche"]
const LOUD := ["antrieb", "werft"]

## Ziele stehen in NEED statt hier, weil sie mit jeder Stufe wachsen, siehe goal().
const PROJECTS := {
	"forschung": {"name": "Forschung", "title": "Sternensonde", "our": "Eure Sternensonde", "special": "denker", "goal": {}, "extra": {},
		"desc": "Klein und sehr schnell, gesteuert von einer künstlichen Intelligenz. Braucht vor allem Antrieb.", "reward": "Startet am Ende von Woche 12, egal was fertig ist", "pay": {}},
	"industrie": {"name": "Industrie", "title": "Werftschiff", "our": "Euer Werftschiff", "special": "werft", "goal": {}, "extra": {},
		"desc": "Ein Schiff, das unterwegs neue Schiffe baut. Braucht vor allem Rumpf.", "reward": "Startet am Ende von Woche 12, egal was fertig ist", "pay": {}},
	"menschen": {"name": "Menschen", "title": "Generationenschiff", "our": "Euer Generationenschiff", "special": "arche", "goal": {}, "extra": {},
		"desc": "Eine ganze Stadt reist mit, die Enkel kommen an. Braucht vor allem Passagiere.", "reward": "Startet am Ende von Woche 12, egal was fertig ist", "pay": {}},
}

const LAST := 3                     # höchste Stufe
## Stufe -> wohin das Schiff kommt: at für „Bis zu …“, end für die Bilanz.
const STAGES := {
	1: {"name": "Rand des Sonnensystems", "to": "den Rand des Sonnensystems", "end": "hat den Rand des Sonnensystems erreicht"},
	2: {"name": "Der nächste Stern", "to": "den nächsten Stern", "end": "hat den nächsten Stern erreicht"},
	3: {"name": "Quer durch die Galaxis", "to": "die Reise quer durch die Galaxis", "end": "reist quer durch die Galaxis"},
}
## Richtung -> Stufe -> Güte je Teil. Die Summen sind in jeder Richtung gleich, tests/bots/sternenschiff.gd prüft das.
const NEED := {
	"forschung": {2: {"rumpf": 3, "antrieb": 5, "energie": 4, "passagiere": 2}, 3: {"rumpf": 6, "antrieb": 8, "energie": 6, "passagiere": 4}},
	"industrie": {2: {"rumpf": 5, "antrieb": 3, "energie": 4, "passagiere": 2}, 3: {"rumpf": 8, "antrieb": 6, "energie": 6, "passagiere": 4}},
	"menschen": {2: {"rumpf": 3, "antrieb": 2, "energie": 4, "passagiere": 5}, 3: {"rumpf": 6, "antrieb": 4, "energie": 6, "passagiere": 8}},
}
const SUPPLY := {1: 0, 2: 1, 3: 2}  # so viel muss von jeder Ware an Bord sein

var loads := {"rumpf": 0, "antrieb": 0, "energie": 0, "passagiere": 0}     # so oft wurde jedes Teil mit Waren verbessert
var bonus := {"rumpf": 0, "antrieb": 0, "energie": 0, "passagiere": 0}     # aus Zwickmühle und Startflug, darf auch negativ sein
var given := {}                     # was andere Projekte zuletzt beitrugen, siehe read_projects(). So kommt der Editor ohne Kampagne aus
var aboard: Array = []              # wer aus der Besatzung mitfliegt
var farewell := false               # ist entschieden, wer mitfliegt?
var departed := {}                  # nach dem Start: {"stage", "week", "kind", "parts"}


func _init() -> void:
	setup("starship", "Sternenschiff", "z", TYPES, ORDER, LOUD, PROJECTS)
	dilemma = Message.ANSWERS
	dilemma_news = Message.NEWS


# --- Besprechung -----------------------------------------------------------------------

## Ab Woche OPENS die Richtung, in der letzten Woche der Abschied. Das Schiff wartet nicht, bis andere Projekte fertig sind.
## Der Schritt heißt „schiff“ und nicht „richtung“, weil am selben Montag ein Zukunftsprojekt nach seiner Richtung fragen kann.
func question(c) -> Dictionary:
	if not Parts.playable.get(key, false) or not departed.is_empty():
		return {}
	read_projects(c)
	var out := super.question(c)
	if not out.is_empty():
		return out
	if kind == "" and c.week >= OPENS:
		return {"stage": "schiff", "options": KINDS, "rank": START, "file": "direction"}
	if kind != "" and not farewell and c.week >= c.WEEKS and not c.team.crew.members.is_empty():
		return {"stage": "abschied", "options": ["los"], "rank": FOLLOW}
	return {}


func answer(c, stage: String, choice: String, who: int) -> void:
	if stage == "abschied":
		farewell = true
	else:
		super.answer(c, stage, choice, who)


## Das Schiff entsteht neben allem anderen und hält kein Projekt auf.
func busy() -> bool:
	return false


func start(c, what: String, who: int) -> void:
	super.start(c, what, who)
	modules = [{"uid": "z0", "type": "kern", "x": CORE.x, "y": CORE.y, "name": "Brücke", "color": 0, "state": "gebaut", "by": -1, "side": -1, "again": false}]


## Halb fertig ist es, wenn die Hälfte der Module steht, die zählen: Platz für die Zwickmühle.
func half() -> bool:
	return built().size() > PARTS.size()


## Fertig wird es nie, es startet. Deshalb zahlt es auch nichts aus.
func complete() -> bool:
	return false


# --- Bauen -----------------------------------------------------------------------------

func place_problem(uid: String, c: Vector2i) -> String:
	if not departed.is_empty():
		return "Das Sternenschiff ist schon unterwegs"
	if is_core(uid):
		return "Die Brücke bleibt, wo sie ist"
	return super.place_problem(uid, c).replace("der Station", "des Schiffs")


## Auch bezahlte Teile brauchen Halt, denn sie stehen sofort. Nach dem Start baut hier niemand mehr.
func build_problem(uid: String) -> String:
	if not departed.is_empty():
		return "Das Sternenschiff ist schon unterwegs"
	if approach(uid) >= 0:
		return ""
	return "Kein Weg hinein: Lasst neben dem Feld eine Seite frei" if DIRS.any(func(d: Vector2i) -> bool: return not find_at(built(), cell(find(uid)) + d).is_empty()) else "Erst muss der Nachbar fertig sein"


## Schiffsteile sind keine Fracht: Was ihr bezahlt, setzt die Werft gleich ein.
func register(m: Dictionary) -> void:
	m["state"] = "gebaut"


func parts_price(uid: String, fine := false) -> int:
	return PARTS_PRICE + (2 if types[find(uid)["type"]].has("only") else 0) - int(fine)


func line_problem() -> String:
	return "Das Schiff baut die Werft, hier braucht ihr keine Frachtlinien"


# --- Waren verladen -----------------------------------------------------------------------

## Was die nächste Ladung für dieses Teil kostet: Ware -> Anzahl. Jede weitere kostet mehr. {} wenn nichts mehr hineinpasst.
func load_cost(part: String) -> Dictionary:
	return cost_at(part, loads[part]) if loads[part] < LOADS_MAX else {}


## Die Energie braucht von allem etwas, die anderen Teile je eine Ware.
static func cost_at(part: String, n: int) -> Dictionary:
	match part:
		"rumpf": return {"bauteile": n + 2}
		"antrieb": return {"treibstoff": n + 2}
		"passagiere": return {"schmuck": n + 2}
	return {"treibstoff": 1, "bauteile": 1, "schmuck": 1}


## Was ihr dafür wirklich hergebt: Ware -> Anzahl. Fehlt eine Ware, tauscht die Werft TRADE andere gegen eine,
## zuerst von dem, wovon am meisten übrig ist. {} wenn es auch so nicht reicht.
func payment(c, part: String) -> Dictionary:
	var cost := load_cost(part)
	var left: Dictionary = c.team.goods.duplicate()
	var out := {}
	var lack := 0
	for g in cost:
		var n := mini(cost[g], left[g])
		left[g] -= n
		out[g] = n
		lack += TRADE * (cost[g] - n)
	for i in lack:
		var most: String = Goods.KEYS.reduce(func(a: String, b: String) -> String: return b if left[b] > left[a] else a)
		if left[most] == 0:
			return {}
		left[most] -= 1
		out[most] = out.get(most, 0) + 1
	return out


## Leerer Text heißt: Ihr könnt dieses Teil jetzt mit Waren verbessern.
func equip_problem(c, part: String) -> String:
	if not departed.is_empty():
		return "Das Sternenschiff ist schon unterwegs"
	if kind == "":
		return "Wählt erst in der Besprechung eine Richtung"
	if load_cost(part).is_empty():
		return "Mehr passt nicht hinein"
	return "Dafür braucht ihr %s zu Hause. Fehlt eine Ware, ersetzen sie zwei andere" % Goods.text(load_cost(part)) if payment(c, part).is_empty() else ""


## Verlädt Waren und macht das Teil um eins besser. Leerer Text heißt: hat geklappt.
func equip(c, player: int, part: String) -> String:
	var problem := equip_problem(c, part)
	if problem != "":
		return problem
	var paid := payment(c, part)
	for g in paid:
		c.team.goods[g] -= paid[g]
	Goods.Fusion.trim(c.team)
	loads[part] += 1
	c.week_log.append([player, "Fürs Sternenschiff verladen: %s" % Goods.text(paid)])
	c.news.append([1 - player, "Spieler %d verbessert das Sternenschiff: %s" % [player + 1, PART_INFO[part]["name"]]])
	c.log_events.append(["ship_load", player, {"part": part, "goods": paid, "week": c.week}])
	return ""


## Alle Waren an Bord, nach dem Tausch: Ware -> Anzahl. what sind Ladungen je Teil wie loads.
static func supplies(what: Dictionary) -> Dictionary:
	var out := {}
	for g in Goods.KEYS:
		out[g] = 0
	for part in PARTS:
		for n in what[part]:
			var cost := cost_at(part, n)
			for g in cost:
				out[g] += cost[g]
	return out


## Für die Zwickmühle und den Startflug: macht ein Teil dauerhaft besser oder schlechter. Unter die einfache Ausführung fällt keins.
func add_bonus(part: String, n: int) -> void:
	bonus[part] += n


# --- Wie gut es ist -------------------------------------------------------------------------

## Liest über ship_part(), was die anderen Projekte beitragen: Teil oder „geld“ -> Wert. Unbekanntes zählt nicht.
func read_projects(c) -> Dictionary:
	given = {}
	for p in c.team.projects.values():
		if p == self:
			continue
		var part: Dictionary = p.ship_part(c)
		for k in part:
			if k in PARTS or k == "geld":
				given[k] = int(given.get(k, 0)) + maxi(0, int(part[k]))
	return given


## Der Grundriss wie überall, dazu unter den Namen der vier Teile ihre ganze Güte. So zeigt der Editor beides.
func measure(list: Array, staff := {}, crew = {}) -> Dictionary:
	var out := super.measure(list, staff, crew)
	var sources := _sources(list, out, loads, given, bonus, kind)
	for part in PARTS:
		out[part] = sources[part]["summe"]
	return out


## Je Teil, woher seine Güte kommt: grund, module, besonders, schief, ladung, projekte, bonus, geld und summe.
func _sources(list: Array, layout: Dictionary, packed: Dictionary, gifts_in: Dictionary, extra: Dictionary, what: String) -> Dictionary:
	var out := {}
	for part in PARTS:
		var s := {"grund": SIMPLE, "module": mini(MODULES_MAX, _working(list, layout, PART_INFO[part]["module"])), "besonders": 0, "schief": 0,
			"ladung": packed[part], "projekte": mini(GIVEN_MAX, gifts_in.get(part, 0)), "bonus": extra[part], "geld": 0}
		for t in types:
			if types[t].get("part", "") == part and types[t]["only"] == what and _working(list, layout, t) > 0:
				s["besonders"] = SPECIAL
		if part == "antrieb" and layout["spin"] != 0.0:
			s["schief"] = -1
		out[part] = s
		_sum(s)
	for i in mini(MONEY_MAX, int(gifts_in.get("geld", 0)) / MONEY_STEP):
		var weak := _weakest(out, what)
		out[weak]["geld"] += 1
		_sum(out[weak])
	return out


static func _sum(s: Dictionary) -> void:
	s.erase("summe")
	s["summe"] = maxi(SIMPLE, s.values().reduce(func(a: int, b: int) -> int: return a + b, 0))


## So viele fertige Module dieser Art arbeiten voll: mit Strom, ohne Lärm daneben, Reaktoren mit Platz zum Kühlen.
func _working(list: Array, layout: Dictionary, type: String) -> int:
	return list.filter(func(m: Dictionary) -> bool:
		return m["type"] == type and layout["yield"].get(m["uid"], 0.0) >= 1.0 and (type != "solar" or DIRS.size() - around(list, m).size() >= 2)).size()


## Das Teil, dem zur nächsten Stufe am meisten fehlt.
static func _weakest(sources: Dictionary, what: String) -> String:
	for stage in [2, LAST]:
		var best := ""
		var most := 0
		for part in PARTS:
			var gap: int = need(what, stage)[part] - sources[part]["summe"]
			if gap > most:
				most = gap
				best = part
		if best != "":
			return best
	return PARTS[0]


## Was eine Stufe von jedem Teil verlangt. Stufe 1 schafft jedes Schiff.
static func need(what: String, stage: int) -> Dictionary:
	if stage < 2:
		return {"rumpf": SIMPLE, "antrieb": SIMPLE, "energie": SIMPLE, "passagiere": SIMPLE}
	return NEED[what if what != "" else KINDS[0]][mini(stage, LAST)]


## Diese Stufe erreicht das Schiff: 1, 2 oder 3.
static func _stage(sources: Dictionary, stock_in: Dictionary, what: String) -> int:
	for stage in [LAST, 2]:
		var want := need(what, stage)
		if PARTS.all(func(p: String) -> bool: return sources[p]["summe"] >= want[p]) and Goods.KEYS.all(func(g: String) -> bool: return stock_in[g] >= SUPPLY[stage]):
			return stage
	return 1


## Für den Editor: was die nächste Stufe verlangt. Vor der Wahl der Richtung leer.
func goal(what: String) -> Dictionary:
	if kind == "":
		return {}
	var list := built()
	return need(what, _stage(_sources(list, super.measure(list), loads, given, bonus, what), supplies(loads), what) + 1).duplicate()


func checklist(list: Array) -> Array:
	if project.is_empty():
		return []
	var now := measure(list)
	var want := goal(kind)
	return PARTS.map(func(p: String) -> Array: return [p, now[p], want[p], now[p] >= want[p]])


## Alles über das Schiff, wie es gerade ist. what_if ändert nur für diese Rechnung etwas:
## kind (Richtung), modules (Grundriss, sonst zählt das Fertige), load (Teil, das eine Ladung bekommt), bonus (Teil -> Güte),
## projects (Beiträge wie aus ship_part(), kommen dazu).
## Ergebnis: kind, title (Name des Schiffs), stage (1 bis 3), name (wohin es kommt), next (nächste Stufe, 0 auf der höchsten),
## parts (Teil -> name, value, need, look, sources), supplies (Waren an Bord), supply_need (davon je Ware nötig),
## missing (Sätze, was zur nächsten Stufe fehlt).
func status(c, what_if := {}) -> Dictionary:
	if not departed.is_empty() and what_if.is_empty():
		return departed["status"]
	var gifts_in := read_projects(c).duplicate()
	for k in what_if.get("projects", {}):
		gifts_in[k] = gifts_in.get(k, 0) + what_if["projects"][k]
	var packed := loads.duplicate()
	if what_if.has("load"):
		packed[what_if["load"]] = mini(LOADS_MAX, packed[what_if["load"]] + 1)
	var extra := bonus.duplicate()
	for part in what_if.get("bonus", {}):
		extra[part] += what_if["bonus"][part]
	var what: String = what_if.get("kind", kind)
	var list: Array = what_if.get("modules", built())
	var layout := super.measure(list)
	var sources := _sources(list, layout, packed, gifts_in, extra, what)
	var stock_in := supplies(packed)
	var stage := _stage(sources, stock_in, what)
	var out := {"kind": what, "title": projects[what]["title"] if what != "" else name, "stage": stage, "name": STAGES[stage]["name"], "next": 0 if stage == LAST else stage + 1,
		"parts": {}, "supplies": stock_in, "supply_need": SUPPLY[mini(LAST, stage + 1)], "missing": []}
	var want := need(what, stage + 1)
	for part in PARTS:
		var value: int = sources[part]["summe"]
		out["parts"][part] = {"name": PART_INFO[part]["name"], "value": value, "need": want[part], "look": look(value), "sources": sources[part]}
		if stage < LAST and value < want[part]:
			out["missing"].append("%s: %d von %d. %s" % [PART_INFO[part]["name"], value, want[part], _advice(part, list, layout, sources[part], packed, what)])
	if stage < LAST:
		for g in Goods.KEYS:
			if stock_in[g] < SUPPLY[stage + 1]:
				out["missing"].append("%s: %d von %d an Bord. Verladet mehr davon." % [Goods.LIST[g]["name"], stock_in[g], SUPPLY[stage + 1]])
	return out


static func look(value: int) -> String:
	for l in LOOKS:
		if value >= l[0]:
			return l[1]
	return LOOKS[-1][1]


## Was dieses Teil besser macht, das Naheliegende zuerst, höchstens zwei Vorschläge.
func _advice(part: String, list: Array, layout: Dictionary, s: Dictionary, packed: Dictionary, what: String) -> String:
	var type: String = PART_INFO[part]["module"]
	var ideas: Array = []
	if s["schief"] < 0:
		ideas.append("rückt den Schwerpunkt zur Brücke")
	if s["module"] < MODULES_MAX:
		var there := list.filter(func(m: Dictionary) -> bool: return m["type"] == type).size()
		if there <= s["module"]:
			ideas.append("baut %s" % types[type]["name"])
		elif list.any(func(m: Dictionary) -> bool: return m["type"] == type and m["uid"] in layout["dark"]):
			ideas.append("sorgt für mehr Strom")
		else:
			ideas.append("lasst neben dem Reaktor zwei Felder frei" if type == "solar" else "versetzt die Kabinen weg vom Lärm")
	for t in types:
		if types[t].get("part", "") == part and types[t]["only"] == what and s["besonders"] == 0:
			ideas.append("baut %s" % types[t]["name"] if not list.any(func(m: Dictionary) -> bool: return m["type"] == t) else "gebt dem Modul %s Strom" % types[t]["name"])
	if packed[part] < LOADS_MAX:
		ideas.append("verladet %s" % Goods.text(cost_at(part, packed[part])))
	if s["projekte"] < GIVEN_MAX and Parts.playable.get(PART_INFO[part]["project"], false):     # nur raten, was ihr auch wählen könnt
		ideas.append("hier hilft %s" % PART_INFO[part]["from"])
	var text := " oder ".join(ideas.slice(0, 2))
	return text.left(1).to_upper() + text.substr(1) + "." if text != "" else "Mehr geht hier nicht."


## Vorschau vor einer Entscheidung, what_if wie bei status(): now und then sind beide Zustände,
## changes nur die Teile, die sich ändern: Teil -> [vorher, nachher].
func preview(c, what_if: Dictionary) -> Dictionary:
	var out := {"now": status(c), "then": status(c, what_if), "changes": {}}
	for part in PARTS:
		var a: int = out["now"]["parts"][part]["value"]
		var b: int = out["then"]["parts"][part]["value"]
		if a != b:
			out["changes"][part] = [a, b]
	return out


# --- Abschied und Start -------------------------------------------------------------------------

## Plätze für Leute aus eurer Besatzung.
func seats() -> int:
	return measure(built())["platz"]


## Nimmt jemanden aus der Besatzung mit oder lässt die Person hier. Leerer Text heißt: hat geklappt.
func board(c, id: String, on: bool) -> String:
	if not departed.is_empty():
		return "Das Sternenschiff ist schon unterwegs"
	if not id in c.team.crew.members:
		return "Gehört nicht zu eurer Besatzung"
	if not on:
		aboard.erase(id)
	elif not id in aboard:
		if aboard.size() >= seats():
			return "An Bord ist kein Platz mehr, baut Kabinen an"
		aboard.append(id)
	return ""


## Was die Antwort auf die Botschaft der Erde bringt.
func solve(c, choice: String) -> void:
	Message.solve(self, c, choice)


## Den letzten Start der Runde fliegt ihr selbst, siehe Campaign.keeps_last(). Ein Stand aus der Zeit, bevor das Schiff eine
## Richtung hatte, endet wie früher: Dann startet es von allein, siehe week().
func wants_last_flight(_c) -> bool:
	return Parts.playable.get(key, false) and kind != "" and departed.is_empty()


## Das Schiff startet und nimmt mit, was fertig ist. Danach ändert sich nichts mehr. Gibt departed zurück, auch beim zweiten Aufruf.
func depart(c, player := -1) -> Dictionary:
	if departed.is_empty():
		var now := status(c)
		departed = {"stage": now["stage"], "week": c.week, "kind": now["kind"], "status": now}
		var text := ending(now)
		c.chronicle.append([c.week, maxi(player, 0), now["name"]])      # der ganze Satz passt dort nicht
		c.news.append([-1, text])
		c.log_events.append(["ship_start", player, {"stage": now["stage"], "kind": now["kind"], "week": c.week}])
	return departed


## Die Zwickmühle meldet sich hier, weil am Schiff niemand andockt, nach der letzten Woche ist es zu spät dafür.
## Dann bricht das Schiff auf, mit den Noten aus eurem Startflug, falls ihr ihn geflogen habt.
func week(c, _staff: Dictionary, _lines: Array, made: Array) -> int:
	if not Parts.playable.get(key, false):
		return 0
	if c.week < c.WEEKS:
		check_dilemma(c)
	else:
		var now: Dictionary = depart(c)["status"]
		made.append(["Das Sternenschiff ist gestartet", now["name"]])
	return 0


## Der Satz zum Ergebnis, now kommt aus status().
static func ending(now: Dictionary) -> String:
	return "%s %s" % [PROJECTS[now["kind"]]["our"] if now["kind"] != "" else "Euer Sternenschiff", STAGES[now["stage"]]["end"]]


func summary() -> Array:
	if departed.is_empty():
		return []
	var now: Dictionary = departed["status"]
	return [", ".join(PARTS.map(func(p: String) -> String: return "%s %d" % [now["parts"][p]["name"], now["parts"][p]["value"]])), ending(now)]


# --- Speichern -------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return super.to_dict().merged({"loads": loads, "bonus": bonus, "given": given, "aboard": aboard, "farewell": farewell, "departed": departed})


func from_dict(d: Dictionary) -> void:
	super.from_dict(d)
	for part in PARTS:
		loads[part] = int(d.get("loads", {}).get(part, 0))
		bonus[part] = int(d.get("bonus", {}).get(part, 0))
	given = _whole(d.get("given", {}))
	aboard = d.get("aboard", [])
	farewell = d.get("farewell", false)
	departed = _whole(d.get("departed", {}))


## JSON kennt nur Kommazahlen, hier sind alle Zahlen ganz.
static func _whole(what):
	if what is Dictionary:
		var out := {}
		for k in what:
			out[k] = _whole(what[k])
		return out
	if what is Array:
		return what.map(func(v): return _whole(v))
	return int(what) if what is float else what
