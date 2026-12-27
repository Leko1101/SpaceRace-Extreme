extends "res://scripts/projects/project.gd"
## Marsstadt: Eine Stadt in dünner Luft, die Fusionstreibstoff herstellt. Noch ausgeschaltet.
##
## Das hier ist der Rahmen: Namen, Texte und Funktionen stehen fest, Zahlen und Antworten sind erste Werte. Regeln: Issue 71.
##
## Der Bauplatz ist die Stadt von oben, unter manchen Feldern liegt Eis. Statt des Gleichgewichts zählen die Kuppeln: Wohnen und
## Gärten arbeiten nur unter einer Kuppel, und eine Kuppel deckt die vier Felder neben sich ab.
##
## Der Mars ist weit weg: Module kommen nur in einer Woche an, in der jemand das Startfenster getroffen hat, siehe window_hit().
## Zusätzlicher Zustand eines Moduls: "unterwegs" (zu weit weg gelandet, der Rover holt es bis zum Wochenende).

const Bodies = preload("res://scripts/bodies.gd")
const Base = preload("res://scripts/projects/moonbase.gd")

const PLAYABLE := false

const CLOSE := Base.CLOSE           # Landen wie am Mond: bis hier Punktlandung,
const NEAR := Base.NEAR             # bis hier steht das Modul sofort,
const FAR := Base.FAR               # und bis hier holt es der Rover
const ANGLE := PI * 0.3             # hier auf dem Mars liegt der Landeplatz, als Winkel wie in ship.gd
const PAD := 66.0                   # so weit rechts vom ersten Modul liegt er, in Metern
const WINDOW_EVERY := 2             # alle so viele Wochen öffnet sich ein Startfenster, das erste zum Baubeginn

const DOMES := ["kuppel", "stadtkuppel"]
const NEEDS_DOME := ["wohnen", "garten"]
const NEEDS_ICE := ["bohrer", "eislabor"]
## Eis unter dem Boden: Feld -> Menge je Woche.
const ICE := {Vector2i(0, 1): 3, Vector2i(1, 1): 2, Vector2i(1, 3): 1, Vector2i(5, 0): 2, Vector2i(5, 3): 2, Vector2i(6, 3): 3}
const FUSION_VALUE := 2             # so viel mal weiter kommt eine Rakete mit Fusionstreibstoff, siehe production/mars.gd
const SHIP_DRIVE := 2               # Antrieb fürs Sternenschiff, mit einem Fusionswerk einer mehr

const TYPES := {
	"kern": {"name": "Landestation", "mass": 0.9, "cost": 0, "need": 0, "fuel": 0.5, "desc": "Muss als Erstes landen: 2 Strom, 2 Plätze, 1 Dock und eine halbe Tankfüllung für den Rückflug."},
	"solar": {"name": "Solar", "mass": 0.4, "cost": 140, "need": 0, "desc": "2 Strom je freiem Feld daneben, höchstens 4."},
	"kuppel": {"name": "Kuppel", "mass": 0.7, "cost": 200, "need": 1, "desc": "Hält Luft und Wärme auf den vier Feldern daneben. Nur dort kann man wohnen und gärtnern."},
	"wohnen": {"name": "Wohnen", "mass": 0.7, "cost": 200, "need": 1, "desc": "2 Plätze, mit Garten daneben 3, neben Lärm nur 1. Muss neben einer Kuppel stehen."},
	"garten": {"name": "Garten", "mass": 0.6, "cost": 170, "need": 1, "job": true, "geld": 80, "desc": "80 € je Woche. Wohnen daneben bekommt einen Platz mehr. Muss neben einer Kuppel stehen."},
	"labor": {"name": "Labor", "mass": 0.7, "cost": 240, "need": 2, "job": true, "wissen": 16, "desc": "16 Wissen je Woche. Will Ruhe."},
	"dock": {"name": "Landefeld", "mass": 0.5, "cost": 170, "need": 1, "desc": "Platz für eine Frachtlinie. Laut: stört Labor und Wohnen daneben."},
	"bohrer": {"name": "Eisbohrer", "mass": 0.8, "cost": 260, "need": 1, "job": true, "desc": "Holt Eis aus dem Boden. Bringt nur etwas auf einem Feld mit Eis. Laut."},
	"fusionswerk": {"name": "Fusionswerk", "mass": 1.0, "cost": 300, "need": 2, "job": true, "fuel": 0.5, "desc": "Macht aus Eis Fusionstreibstoff, wenn hier oder am Bohrer jemand arbeitet. Füllt Raketen auf. Laut."},
	"eislabor": {"name": "Eislabor", "mass": 1.0, "cost": 420, "need": 2, "job": true, "wissen": 32, "only": "forschung", "desc": "32 Wissen je Woche: Es sucht nach Leben unter dem Eis und muss auf einem Feld mit Eis stehen. Nur beim Projekt Forschung."},
	"baufabrik": {"name": "Baufabrik", "mass": 1.2, "cost": 420, "need": 2, "job": true, "geld": 280, "only": "industrie", "desc": "280 € je Woche und jede zweite Woche ein geschenktes Modul: Die Fabrik erweitert sich selbst. Laut. Nur beim Projekt Industrie."},
	"stadtkuppel": {"name": "Stadtkuppel", "mass": 1.1, "cost": 420, "need": 1, "job": true, "geld": 140, "seats": 4, "only": "menschen", "desc": "Eine Kuppel mit Park: 4 Plätze und 140 € je Woche. Nur beim Projekt Menschen."},
}
const ORDER: Array[String] = ["solar", "kuppel", "wohnen", "garten", "labor", "dock", "bohrer", "fusionswerk", "eislabor", "baufabrik", "stadtkuppel"]
const LOUD := ["dock", "bohrer", "fusionswerk", "baufabrik"]

const PROJECTS := {
	"forschung": {"name": "Forschung", "title": "Leben unter dem Eis", "special": "eislabor", "goal": {"wissen": 45, "platz": 4}, "extra": {},
		"desc": "Unter dem Eis könnte etwas leben. Ein Eislabor sucht danach.", "reward": "Zum Abschluss: 120 Wissen, und die günstigste offene Teileforschung geschenkt", "pay": {"wissen": 120, "teil": true}},
	"industrie": {"name": "Industrie", "title": "Wachsende Fabrikstadt", "special": "baufabrik", "goal": {"geld": 350, "docks": 2}, "extra": {},
		"desc": "Fabriken, die sich selbst erweitern.", "reward": "Zum Abschluss: 3000 €", "pay": {"geld": 3000}},
	"menschen": {"name": "Menschen", "title": "Kuppelstadt", "special": "stadtkuppel", "goal": {"platz": 12, "geld": 200}, "extra": {},
		"desc": "Gärten und Wohnungen unter leuchtenden Kuppeln.", "reward": "Zum Abschluss: noch jemand für eure Besatzung und 1000 €", "pay": {"geld": 1000, "leute": 1}},
}

## Zur Hälfte zieht ein Staubsturm auf: abschalten oder durchhalten.
const STORM := {
	"ruhe": {"title": "Alles abschalten", "desc": "Die Stadt macht zwei Wochen lang die Luken zu.", "gain": "Kein Modul geht kaputt, und in der Ruhe plant ihr voraus: Das nächste Modul kostet nichts", "cost": "Zwei Wochen lang bringt die Stadt kein Geld, kein Wissen und keinen Fusionstreibstoff"},
	"voll": {"title": "Weiterarbeiten", "desc": "Der Sturm treibt Windräder an, alles läuft auf Hochtouren.", "gain": "Zwei Wochen lang bringt die Stadt das Doppelte", "cost": "Danach ist mit 50 % ein Modul kaputt. Ein neues kostet die Hälfte."},
}
const HALF := 3                     # so viele Module nach der Landestation gilt das Projekt als halb fertig
const STORM_WEEKS := 2
const STORM_RISK := 0.5             # so oft geht beim Weiterarbeiten ein Modul kaputt
const SEARCH_WEEKS := 2.0           # so viele volle Arbeitswochen im Eislabor dauert die Suche nach Leben
const DISCOVERY := 150              # Wissen für die Entdeckung, es gibt sie nur einmal
const GROW_WEEKS := 2.0             # so oft baut eine Baufabrik ein Modul

var founded := 0                    # Woche des Baubeginns, danach richten sich die Startfenster
var window_week := 0                # in dieser Woche hat zuletzt jemand das Startfenster getroffen, 0 = noch nie
var storm_left := 0                 # so viele Wochen dauert der Sturm noch
var search := 0.0                   # so weit ist die Suche nach Leben unter dem Eis, 0 bis 1
var fusion := 0                     # so viele Stücke Treibstoff im Lager sind Fusionstreibstoff, siehe production/mars.gd
var growth := 0.0                   # so weit ist die Baufabrik mit dem nächsten Modul, 0 bis 1


func _init() -> void:
	setup("mars", "Marsstadt", "r", TYPES, ORDER, LOUD, PROJECTS)
	dilemma = STORM
	dilemma_news = "Auf dem Mars zieht ein Staubsturm auf eure Stadt zu. Am Montag entscheidet ihr, was ihr tut."


## Die Landestation liegt gleich in der Werkstatt und muss als Erstes landen.
func start(c, what: String, who: int) -> void:
	super.start(c, what, who)
	founded = c.week
	modules = [{"uid": "r0", "type": "kern", "x": CORE.x, "y": CORE.y, "name": "Landestation", "color": 0, "state": "bereit", "by": -1, "side": -1, "again": false}]
	register(modules[0])


## Steht die Landestation? Erst dann kommt etwas anderes an.
func open() -> bool:
	return find("r0").get("state", "") == "gebaut"


func place_problem(uid: String, c: Vector2i) -> String:
	if is_core(uid):
		return "Die Landestation bleibt, wo sie ist"
	return super.place_problem(uid, c).replace("Dann hinge ein Teil der Station lose im All", "Dann stünde ein Teil der Stadt allein")


func remove_problem(uid: String) -> String:
	if is_core(uid) or find(uid).get("state", "") in ["gebaut", "unterwegs"]:
		return "Gelandete Module könnt ihr versetzen, aber nicht wegnehmen"
	return super.remove_problem(uid)


## Alle Module kommen über den Landeplatz. [0] heißt: Er ist bereit, und daneben steht schon etwas Fertiges.
func approaches(uid: String) -> Array:
	var m := find(uid)
	if m.is_empty():
		return []
	if is_core(uid):
		return [0]
	return [0] if open() and connected(built().filter(func(o: Dictionary) -> bool: return o["uid"] != uid) + [m]) else []


func line_problem() -> String:
	return "Landet erst zwei Module selbst, dann geht es auch automatisch" if manual < LINE_AFTER else super.line_problem()


# --- Kuppeln und Eis. list ist ein Grundriss: built() für das Fertige, modules für den Plan ----------------------

## Diese Felder deckt eine Kuppel auf Feld c ab, ohne ihr eigenes.
func dome_cells(c: Vector2i) -> Array:
	return DIRS.map(func(d: Vector2i) -> Vector2i: return c + d).filter(inside)


## Die Kuppeln, die dieses Feld abdecken. dark sind Module ohne Strom, wie in measure()["dark"], sie zählen nicht.
func domes_over(list: Array, c: Vector2i, dark: Array = []) -> Array:
	return list.filter(func(m: Dictionary) -> bool: return m["type"] in DOMES and not m["uid"] in dark and c in dome_cells(cell(m)))


func covered(list: Array, c: Vector2i, dark: Array = []) -> bool:
	return not domes_over(list, c, dark).is_empty()


## So viel Eis liegt unter diesem Feld, 0 = keins.
func ice_at(c: Vector2i) -> int:
	return ICE.get(c, 0)


## Zweite Regel wie überall. Was eine Kuppel braucht und keine hat, zählt nicht mit. Dazu kommt in measure(): draussen, die
## Kennungen dieser Module.
func yields(list: Array, staff: Dictionary, crew, out: Dictionary) -> void:
	var outside := list.filter(func(m: Dictionary) -> bool: return m["type"] in NEEDS_DOME and not covered(list, cell(m), out["dark"]))
	out["draussen"] = outside.map(func(m: Dictionary) -> String: return m["uid"])
	super.yields(list.filter(func(m: Dictionary) -> bool: return not m in outside), staff, crew, out)
	# Was mit einer Punktlandung kam, arbeitet besser, wie am Mond
	for m in list:
		if m.get("fine", false) and out["yield"].get(m["uid"], 0.0) > 0.0:
			var more: float = out["yield"][m["uid"]] * (Base.FINE - 1.0)
			out["yield"][m["uid"]] += more
			out["wissen"] += types[m["type"]].get("wissen", 0) * more
			out["geld"] += types[m["type"]].get("geld", 0) * more
	for m in outside:
		out["yield"][m["uid"]] = 0.0
		out["notes"][m["uid"]] = ["Zu kalt: Hier fehlt daneben eine Kuppel mit Strom"]
	for m in list:
		if m["type"] in NEEDS_ICE and ice_at(cell(m)) == 0:
			out["wissen"] -= types[m["type"]].get("wissen", 0) * out["yield"][m["uid"]]
			out["yield"][m["uid"]] = 0.0
			out["notes"][m["uid"]].append("Hier liegt kein Eis")


## Dritte Regel: Auf festem Boden dreht sich nichts, dafür zählen die Kuppeln, siehe yields().
func balance(_list: Array, _out: Dictionary) -> void:
	pass


# --- Startfenster ----------------------------------------------------------------------------

## Öffnet sich in dieser Woche ein Startfenster zum Mars? Eine Woche ohne ist zum Bauen und Herstellen da.
func window_open(week_no: int) -> bool:
	return founded > 0 and week_no >= founded and (week_no - founded) % WINDOW_EVERY == 0


## Die nächste Woche mit Startfenster, diese zählt mit.
func next_window(week_no: int) -> int:
	while founded > 0 and not window_open(week_no):
		week_no += 1
	return week_no


## Ein Schiff ist im Startfenster auf dem Weg zum Mars. Damit kommen diese Woche auch die Frachtlinien an.
func hit_window(c, player: int) -> void:
	if window_hit(c):
		return
	window_week = c.week
	c.log_events.append(["mars_window", player, {"week": c.week}])


## Module fliegen nur in einer Woche mit Startfenster los.
func flight_problem(c) -> String:
	if window_open(c.week):
		return ""
	var next := next_window(c.week)
	return "Zum Mars geht es erst wieder in Woche %d" % next if next <= c.WEEKS else "Bis zum Ende geht es nicht mehr zum Mars"


## Bauteile kommen wie alles andere nur mit dem Startfenster an. Ohne liegt auf dem Mars nichts zum Bauen.
func stock(c) -> Dictionary:
	return super.stock(c) if window_hit(c) else {"bauteile": 0}


## Hat diese Woche jemand das Startfenster getroffen?
func window_hit(c) -> bool:
	return window_week == c.week


## Ohne getroffenes Startfenster warten die Frachtlinien.
func freight(c, lines_out: Array) -> void:
	if window_hit(c):
		super.freight(c, lines_out)
	elif lines > 0 and next_for_line() != "":
		lines_out.append(["Frachtlinie zum Mars wartet auf ein Startfenster", 0])


# --- Landen neben der Stadt. d = Meter rechts vom Landeplatz -------------------------------------------

## Abstand einer Stelle vom Landeplatz, px und py vom Mittelpunkt des Mars aus wie in ship.gd.
static func pad_gap(px: float, py: float) -> float:
	return wrapf(ANGLE - atan2(py, px), -PI, PI) * Bodies.radius(Bodies.MARS)


## Höhe des Bodens über der glatten Kugel: eben um die Stadt, dahinter Dünen, weit draußen wieder glatt.
static func height(d: float) -> float:
	var away := absf(d)
	return 6.0 * (1.0 - cos((away - 200.0) / 60.0)) * (1.0 - smoothstep(1500.0, 2500.0, away)) if away > 200.0 else 0.0


## Steigung nach rechts als Winkel.
static func slope(d: float) -> float:
	return atan2(height(d + 1.2) - height(d - 1.2), 2.4)


## Wie gut die Landung war: 3 Punktlandung, 2 nah, 1 holt der Rover, 0 zu weit.
static func rating(d: float) -> int:
	return Base.rating("ebene", d)


## Kästen der Stadt für den Zusammenstoß, von der Seite gesehen einer je Spalte: Mitte in Metern [rechts vom Landeplatz, über dem Boden].
func boxes() -> Array:
	var columns := {}
	for m in built():
		columns[m["x"]] = true
	return columns.keys().map(func(x: int) -> Vector2: return Vector2((x - CORE.x) * CELL - PAD, CELL * 0.5))


## Was ein Schiff am Boden über die Stadt wissen muss. tank = so viel Prozent der laufenden Stufe füllt sie auf.
func info() -> Dictionary:
	return {"open": open(), "boxes": boxes(), "tank": measure(built())["tank"]}


## Ein Modul steht auf dem Mars, off Meter neben dem Landeplatz. Gibt die Meldung zurück, "" wenn es wieder mitmuss.
func land(c, player: int, uid: String, off: float) -> String:
	var m := find(uid)
	var how := rating(off)
	if m.get("state", "") != "bereit" or how == 0:
		return ""
	hit_window(c, player)
	m["by"] = player
	m["fine"] = how == 3
	manual += 1
	c.progs[player].stats["docks"] += 1
	c.week_log.append([player, "Auf dem Mars gelandet: %s" % m["name"]])
	c.news.append([1 - player, "Spieler %d hat auf dem Mars gelandet: %s" % [player + 1, m["name"]]])
	c.log_events.append(["mars_landed", player, {"type": m["type"], "off": roundi(off), "rating": how, "week": c.week}])
	if how == 1:
		m["state"] = "unterwegs"
		c.unload(uid)
		return "%s steht neben der Stadt. Der Rover holt es bis zum Wochenende." % m["name"]
	c.fix(uid)
	c.check_project(player, self)
	check_dilemma(c)
	if how == 3 and (types[m["type"]].has("wissen") or types[m["type"]].has("geld")):
		return "Punktlandung! %s arbeitet dafür 10 %% besser." % m["name"]
	return "Punktlandung! %s steht genau richtig." % m["name"] if how == 3 else "%s steht." % m["name"]


# --- Suche unter dem Eis und Fabriken, die sich selbst erweitern --------------------------------------------

## Haben eure Eislabore Leben unter dem Eis gefunden?
func found_life() -> bool:
	return search >= 1.0


## So viel kommt diese Woche zur Suche dazu. out kommt aus measure(). Wer im Eislabor arbeitet, sucht schneller als die Geräte allein.
func search_rate(out: Dictionary) -> float:
	return built().filter(func(m: Dictionary) -> bool: return m["type"] == "eislabor").reduce(func(sum: float, m: Dictionary) -> float: return sum + out["yield"].get(m["uid"], 0.0), 0.0) * storm_factor() / SEARCH_WEEKS


## Gibt das Wissen für die Entdeckung zurück, 0 solange noch gesucht wird und danach.
func _search(out: Dictionary, made: Array) -> int:
	if found_life():
		return 0
	search = minf(1.0, search + search_rate(out))
	if search > 0.999:              # Bruchteile ergeben als Kommazahl nicht genau 1
		search = 1.0
	if not found_life():
		return 0
	made.append(["Große Entdeckung auf dem Mars", "Leben unter dem Eis"])
	return DISCOVERY


## So viel kommt diese Woche zum nächsten geschenkten Modul dazu. Mehrere Fabriken teilen sich eine Baustelle.
func growth_rate(out: Dictionary) -> float:
	return storm_factor() / GROW_WEEKS if built().any(func(m: Dictionary) -> bool: return m["type"] == "baufabrik" and not m["uid"] in out["dark"]) else 0.0


## Die Fabrik stellt das nächste eingezeichnete Modul gleich auf, ohne Geld und ohne Flug. Was schon in der Werkstatt liegt, fliegt
## ihr selbst. Ist nichts eingezeichnet, schenkt sie euch das nächste Modul.
func _grow(c, out: Dictionary, made: Array) -> void:
	growth += growth_rate(out)
	while growth >= 1.0:
		growth -= 1.0
		var next := modules.filter(func(m: Dictionary) -> bool: return m["state"] == "plan" and approach(m["uid"]) >= 0)
		if next.is_empty():
			gifts += 1
			made.append(["Die Baufabrik hat vorgearbeitet", "das nächste Modul kostet nichts"])
			continue
		c.fix(next[0]["uid"])
		made.append(["Die Baufabrik hat gebaut", next[0]["name"]])
		c.check_project(next[0]["by"], self)


# --- Fusionstreibstoff -------------------------------------------------------------------------

## So viel Eis wird diese Woche zu Fusionstreibstoff. 0, wenn Bohrer oder Werk fehlen, dunkel sind oder dort niemand arbeitet.
## Der Staubsturm zählt schon mit. Verbraucht nichts.
func fusion_rate(c) -> int:
	var staff := here(c.team.crew.staff(c.week))
	var fixed := built()
	var dark: Array = measure(fixed, staff, c.team.crew)["dark"]
	var on := fixed.filter(func(m: Dictionary) -> bool: return not m["uid"] in dark)
	var plants := on.filter(func(m: Dictionary) -> bool: return m["type"] == "fusionswerk")
	var drills := on.filter(func(m: Dictionary) -> bool: return m["type"] == "bohrer" and ice_at(cell(m)) > 0)
	if plants.is_empty() or not (plants + drills).any(func(m: Dictionary) -> bool: return staff.has(m["uid"])):
		return 0
	return int(drills.reduce(func(sum: int, m: Dictionary) -> int: return sum + ice_at(cell(m)), 0) * storm_factor())


# --- Staubsturm ---------------------------------------------------------------------------------

func half() -> bool:
	return open() and built().size() > HALF


func solve(_c, choice: String) -> void:
	storm_left = STORM_WEEKS
	if choice == "ruhe":
		gifts += 1


## Tobt der Sturm gerade?
func storm() -> bool:
	return storm_left > 0


## So viel mal mehr bringt die Stadt gerade: 1 ohne Sturm, 0 abgeschaltet, 2 beim Weiterarbeiten.
func storm_factor() -> float:
	return 1.0 if not storm() else (2.0 if dilemma_state == "voll" else 0.0)


## Am Ende des Sturms geht vielleicht das jüngste Modul kaputt, an dem nichts anderes hängt.
func _storm_ends(c, made: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([c.seed_value, "sturm", c.week])
	var fixed := built()
	var loose := fixed.filter(func(m: Dictionary) -> bool: return not is_core(m["uid"]) and connected(fixed.filter(func(o: Dictionary) -> bool: return o != m)))
	if dilemma_state != "voll" or loose.is_empty() or rng.randf() >= STORM_RISK:
		made.append(["Der Staubsturm ist vorbei", "alles steht noch"])
		return
	var m: Dictionary = loose[-1]
	m["state"] = "plan"
	m["again"] = true
	for id in c.team.crew.jobs:
		if c.team.crew.jobs[id] == m["uid"]:
			c.team.crew.jobs[id] = ""
	lines_fit()
	made.append(["Der Staubsturm hat ein Modul zerstört", m["name"]])


# --- Projekt und Woche ------------------------------------------------------------------------------

func week(c, staff: Dictionary, lines_out: Array, made: Array) -> int:
	if modules.is_empty():
		return 0
	var out := measure(built(), here(staff), c.team.crew)
	var factor := storm_factor()
	if out["geld"] * factor > 0:
		lines_out.append([name, int(out["geld"] * factor)])
	var science := int(out["wissen"] * factor) + _search(out, made)
	_grow(c, out, made)
	if storm():
		storm_left -= 1
		if not storm():
			_storm_ends(c, made)
	for m in modules.duplicate():
		if m["state"] == "unterwegs" and approach(m["uid"]) >= 0:
			c.fix(m["uid"])
			made.append(["Der Rover hat gebracht", m["name"]])
			c.check_project(m["by"], self)
	freight(c, lines_out)
	check_dilemma(c)
	return science


## Der Fusionsantrieb fürs Sternenschiff, mit eigenem Fusionswerk ein besserer.
func ship_part(_c) -> Dictionary:
	if finished.is_empty():
		return {}
	return {"antrieb": SHIP_DRIVE + int(built().any(func(m: Dictionary) -> bool: return m["type"] == "fusionswerk"))}


func to_dict() -> Dictionary:
	return super.to_dict().merged({"founded": founded, "window_week": window_week, "storm_left": storm_left, "search": search, "growth": growth, "fusion": fusion})


func from_dict(d: Dictionary) -> void:
	founded = int(d.get("founded", 0))
	window_week = int(d.get("window_week", 0))
	storm_left = int(d.get("storm_left", 0))
	search = float(d.get("search", 0.0))
	growth = float(d.get("growth", 0.0))
	fusion = int(d.get("fusion", 0))
	super.from_dict(d)
