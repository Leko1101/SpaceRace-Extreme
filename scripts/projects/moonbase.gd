extends "res://scripts/projects/project.gd"
## Die Mondbasis: dasselbe Raster wie die Station, aber von der Seite gesehen und auf echtem Boden.
##
## Statt des Gleichgewichts zählt das Gelände: Module brauchen Fels oder ein Modul unter sich, am Hang kosten sie mehr,
## Solar braucht freien Himmel, und eine Mine fördert, was unter ihrer Spalte liegt.
## Eine Kette ist eine Mine und die passende Fabrik. Sie läuft nur, wenn dort jemand arbeitet, und bringt jede Woche Waren.
##
## Zusätzlicher Zustand eines Moduls: "unterwegs" (zu weit weg gelandet, der Rover holt es bis zum Wochenende).

const PLAYABLE := false             # eingeschaltet wird sie mit Issue 31, Tests setzen Parts.moon
const LOUD := ["dock", "raffinerie", "werk", "atelier"]
const MOON := 25000.0               # Radius des Mondes, wie in ship.gd
const PAD := 66.0                   # so weit rechts vom Kern liegt der Landeplatz, in Metern
const PIT := 40.0                   # so tief ist der Schacht zur Lavahöhle
const PIT_HALF := 42.0              # und so breit ist er zu jeder Seite des Landeplatzes
const CLOSE := 25.0                 # Punktlandung: Das Modul arbeitet für immer besser
const NEAR := 400.0                 # bis hier steht es sofort
const FAR := 5000.0                 # bis hier holt es der Rover, dahinter nehmt ihr es wieder mit
const FINE := 1.1                   # Ertrag nach einer Punktlandung
const CARRY := 8                    # so viele Waren passen in ein Schiff
const GOOD_MASS := 0.05

const GOODS: Array[String] = ["treibstoff", "bauteile", "schmuck"]
const GOOD_NAMES := {"treibstoff": "Treibstoff", "bauteile": "Bauteile", "schmuck": "Schmuck"}
const RAW := {"eis": "Eis", "metall": "Metall", "kristall": "Kristalle"}
## Ware -> [Rohstoff, Fabrik]
const CHAINS := {"treibstoff": ["eis", "raffinerie"], "bauteile": ["metall", "werk"], "schmuck": ["kristall", "atelier"]}
const PRICES := {"treibstoff": 110, "bauteile": 120, "schmuck": 220}
const MINES := ["mine", "bergwerk"]

const TYPES := {
	"kern": {"name": "Basislager", "mass": 0.8, "cost": 0, "need": 0, "desc": "Muss als Erstes landen: 4 Strom, 2 Plätze, 1 Rampe und eine halbe Tankfüllung für den Rückflug."},
	"solar": {"name": "Solar", "mass": 0.3, "cost": 120, "need": 0, "desc": "4 Strom. Braucht Licht und freien Himmel über sich."},
	"wohnen": {"name": "Wohnen", "mass": 0.5, "cost": 180, "need": 1, "desc": "3 Plätze, je laute Fabrik daneben einer weniger."},
	"labor": {"name": "Labor", "mass": 0.5, "cost": 220, "need": 2, "job": true, "wissen": 16, "desc": "16 Wissen je Woche. Will Ruhe."},
	"dock": {"name": "Rampe", "mass": 0.4, "cost": 150, "need": 1, "desc": "Platz für eine weitere Frachtlinie. Laut."},
	"mine": {"name": "Mine", "mass": 0.5, "cost": 200, "need": 1, "job": true, "desc": "Fördert, was unter ihr im Boden liegt. Muss auf dem Fels stehen."},
	"raffinerie": {"name": "Raffinerie", "mass": 0.5, "cost": 220, "need": 1, "job": true, "desc": "Macht aus Eis Treibstoff. Neben der Mine 50 % mehr. Laut."},
	"werk": {"name": "Werk", "mass": 0.5, "cost": 220, "need": 1, "job": true, "desc": "Macht aus Metall Bauteile. Neben der Mine 50 % mehr. Laut."},
	"atelier": {"name": "Atelier", "mass": 0.5, "cost": 220, "need": 1, "job": true, "desc": "Macht aus Kristallen Schmuck. Neben der Mine 50 % mehr. Laut."},
	"sternwarte": {"name": "Sternwarte", "mass": 0.7, "cost": 350, "need": 2, "job": true, "wissen": 30, "only": "forschung", "desc": "30 Wissen je Woche. Will Ruhe. Nur beim Projekt Forschung."},
	"bergwerk": {"name": "Bergwerk", "mass": 0.8, "cost": 350, "need": 2, "job": true, "only": "industrie", "desc": "Eine Mine, die doppelt so viel fördert. Nur beim Projekt Industrie."},
	"siedlung": {"name": "Siedlung", "mass": 0.7, "cost": 350, "need": 1, "job": true, "geld": 150, "seats": 4, "only": "menschen", "desc": "4 Plätze und 150 € je Woche. Nur beim Projekt Menschen."},
}
const ORDER: Array[String] = ["solar", "wohnen", "labor", "dock", "mine", "raffinerie", "werk", "atelier", "sternwarte", "bergwerk", "siedlung"]

const PROJECTS := {
	"forschung": {"name": "Forschung", "title": "Mondlabor", "special": "sternwarte", "goal": {"wissen": 40, "ketten": 1}, "extra": {},
		"desc": "Eine Sternwarte ohne störende Luft. Eure Waren werden besser: mehr wert, und Raketen kommen damit weiter.", "reward": "Zum Abschluss: 80 Wissen, und die günstigste offene Teileforschung geschenkt", "pay": {"wissen": 80, "teil": true}},
	"industrie": {"name": "Industrie", "title": "Mondwerft", "special": "bergwerk", "goal": {"ketten": 2, "waren": 10}, "extra": {},
		"desc": "Das Große Bergwerk. Alle Ketten bringen die Hälfte mehr Waren.", "reward": "Zum Abschluss: 2500 €", "pay": {"geld": 2500}},
	"menschen": {"name": "Menschen", "title": "Mondsiedlung", "special": "siedlung", "goal": {"platz": 10, "ketten": 1}, "extra": {},
		"desc": "Hier leben Leute. Zum Baubeginn kommt gleich jemand in eure Besatzung dazu.", "reward": "Zum Abschluss: noch jemand für eure Besatzung und 800 €", "pay": {"geld": 800, "leute": 1}},
}

## Die drei Orte. ground = erste Felszeile je Spalte, ore = Vorkommen je Spalte [Rohstoff, Menge], roof = Spalten unter dem Fels.
const SITES := {
	"suedpol": {"name": "Südpol", "angle": -PI / 2.0, "ground": [4, 4, 5, 5, 5, 4, 3], "roof": [], "shade": 3,
		"ore": {0: ["eis", 3], 1: ["eis", 3], 4: ["metall", 1], 6: ["kristall", 1]},
		"good": "Viel Eis für Treibstoff", "bad": "Dunkel und steil: Nur der kleine Landeplatz ist eben. Licht gibt es erst ab der dritten Lage."},
	"ebene": {"name": "Ebene", "angle": PI / 4.0, "ground": [4, 4, 4, 4, 5, 4, 4], "roof": [], "shade": 9,
		"ore": {0: ["metall", 3], 2: ["metall", 3], 5: ["eis", 1], 6: ["kristall", 1]},
		"good": "Viel Metall für Bauteile, leicht zu landen", "bad": "Meteoriten: Ein Modul ohne etwas darüber kann getroffen werden und steht dann eine Woche still."},
	"hoehle": {"name": "Lavahöhle", "angle": PI * 0.9, "ground": [4, 5, 5, 5, 5, 5, 4], "roof": [0, 1, 2, 3, 4], "shade": 9,
		"ore": {1: ["kristall", 3], 2: ["kristall", 3], 4: ["eis", 1], 6: ["metall", 1]},
		"good": "Viele Kristalle für Schmuck, geschützt vor Meteoriten", "bad": "Ihr müsst in einen 84 m breiten Schacht hinein. Licht gibt es nur in den beiden Spalten rechts."},
}
const SITE_KEYS: Array[String] = ["suedpol", "ebene", "hoehle"]

## Das Signal von der Rückseite des Mondes, wenn das Projekt halb fertig ist.
const SIGNAL := {
	"flug": {"title": "Rakete hinschicken", "desc": "Fliegt diese Woche tief über die Rückseite des Mondes, unter 15 km.", "gain": "80 Wissen und ein legendäres Spezialteil", "cost": "Das kostet Starts, die ihr für die Basis braucht. Nächste Woche ist das Signal weg."},
	"bauen": {"title": "Weiterbauen", "desc": "Das Signal verklingt, dafür packen alle an.", "gain": "Die nächsten zwei Module für die Mondbasis kosten nichts, eins davon steht sofort", "cost": "Was da gefunkt hat, erfahrt ihr nie."},
}
const SIGNAL_KEYS: Array[String] = ["flug", "bauen"]
const HALF := 3                     # so viele Module nach dem Basislager gilt das Projekt als halb fertig

const FERRY_COST := 300             # je Frachtlinie und Woche
const FERRY_LOAD := 6               # so viele Waren bringt sie mit
const PICKUPS := 2                  # so oft müsst ihr Waren selbst holen

var site := ""                      # "", solange es keine Basis gibt
var goods := {"treibstoff": 0, "bauteile": 0, "schmuck": 0}   # wartet auf dem Mond
var signal_state: String:           # die Zwickmühle der Basis: "", wartet, flug, bauen
	get:
		return dilemma_state
	set(value):
		dilemma_state = value
var part := {}                      # angefangene Waren, Bruchteile
var pickups := 0
var meteor := ""                    # Name des zuletzt getroffenen Moduls, für den Wochenbericht


func _init() -> void:
	setup("moonbase", "Mondbasis", "l", TYPES, ORDER, LOUD, PROJECTS)
	dilemma = SIGNAL
	dilemma_stage = "signal"
	dilemma_news = "Von der Rückseite des Mondes kommt ein seltsames Signal. Am Montag sprecht ihr darüber."


# --- Besprechung -----------------------------------------------------------------------

## Nach dem ersten Stationsprojekt folgt die Basis: erst die Richtung, dann der Ort.
func question(c) -> Dictionary:
	var out := super.question(c)
	if out.is_empty() and Parts.moon and c.idle() and site == "" and not c.team.station.finished.is_empty():
		var where: bool = c.plan.get("kind", "") != ""
		return {"stage": "ort" if where else "basis", "options": SITE_KEYS if where else KINDS, "rank": START}
	return out


func answer(c, stage: String, choice: String, who: int) -> void:
	match stage:
		"basis": c.plan["kind"] = choice
		"ort":
			found(choice, c.plan["kind"], who, c.week)
			if kind == "menschen" and not c.team.crew.leftover().is_empty():
				c.plan["turns"] = [who]
			c.plan.erase("kind")
		_: super.answer(c, stage, choice, who)


## Das Signal von der Rückseite: hinfliegen bringt Wissen und ein Teil, weiterbauen schenkt zwei Module.
func solve(c, choice: String) -> void:
	if choice == "bauen":
		gifts = 2
		return
	c.add_extra({"id": "signal", "type": "signal", "name": "Das Signal", "body": 1, "hi": 15000.0, "money": 300, "wissen": 80}, [3, ["merkur", "tank_l", "tank_m"]])


func half() -> bool:
	return open() and built().size() > HALF


## Legt den Bauplatz an. Das Basislager liegt gleich in der Werkstatt.
func found(where: String, what: String, who: int, week: int) -> void:
	site = where
	kind = what
	project = {"kind": what, "lead": who, "week": week}
	modules = [{"uid": "l0", "type": "kern", "x": core().x, "y": core().y, "name": "Basislager", "color": 0, "state": "bereit", "by": -1, "side": -1, "again": false}]
	register(modules[0])


func open() -> bool:
	return site != "" and find("l0")["state"] == "gebaut"


# --- Gelände -------------------------------------------------------------------------

func core() -> Vector2i:
	return Vector2i(3, SITES[site]["ground"][3] - 1) if site != "" else CORE


func rock(c: Vector2i) -> bool:
	return c.y >= SITES[site]["ground"][c.x] or c.y == 0 and c.x in SITES[site]["roof"]


## Steht dieses Feld am Hang? Dort brauchen Module Stützen.
func steep(c: Vector2i) -> bool:
	var g: Array = SITES[site]["ground"]
	return c.y == g[c.x] - 1 and [c.x - 1, c.x + 1].any(func(x: int) -> bool: return x >= 0 and x < COLS and g[x] != g[c.x])


## Vorkommen unter dieser Spalte: [Rohstoff, Menge], [] wenn dort nichts liegt.
func ore(x: int) -> Array:
	return SITES[site]["ore"].get(x, [])


func lit(list: Array, c: Vector2i) -> bool:
	if c.x in SITES[site]["roof"] or c.y >= SITES[site]["shade"]:
		return false
	for y in c.y:
		if not find_at(list, Vector2i(c.x, y)).is_empty():
			return false
	return true


## Module hängen auch schräg zusammen, Röhren überbrücken eine Stufe.
func connected(list: Array) -> bool:
	var open_cells: Array = [core()]
	var seen := {core(): true}
	while not open_cells.is_empty():
		var c: Vector2i = open_cells.pop_back()
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				var o := c + Vector2i(dx, dy)
				if not seen.has(o) and not find_at(list, o).is_empty():
					seen[o] = true
					open_cells.append(o)
	return seen.size() == list.size()


func held_up(list: Array) -> bool:
	return list.all(func(m: Dictionary) -> bool: return rock(cell(m) + Vector2i(0, 1)) or cell(m).y == ROWS - 1 or not find_at(list, cell(m) + Vector2i(0, 1)).is_empty())


func place_problem(uid: String, c: Vector2i) -> String:
	if site == "":
		return "Noch keine Mondbasis"
	if is_core(uid):
		return "Das Basislager bleibt, wo es ist"
	if not inside(c):
		return "Außerhalb des Bauplatzes"
	if rock(c):
		return "Hier ist Fels"
	var there := at(c)
	if not there.is_empty() and there["uid"] != uid:
		return "Hier steht schon etwas"
	var me := find(uid)
	var moved := {"uid": "neu", "type": "", "x": c.x, "y": c.y, "state": "plan"} if me.is_empty() else me.duplicate()
	moved["x"] = c.x
	moved["y"] = c.y
	var list: Array = modules.filter(func(m: Dictionary) -> bool: return m["uid"] != uid) + [moved]
	if not held_up([moved] + list.filter(func(m: Dictionary) -> bool: return m != moved)):
		return "Darunter fehlt Fels oder ein Modul" if not held_up_one(list, c) else "Dann stünde etwas in der Luft"
	if not connected(list):
		return "Module müssen aneinander hängen"
	if moved["type"] in MINES and not rock(c + Vector2i(0, 1)) and c.y < ROWS - 1:
		return "Eine Mine muss auf dem Fels stehen"
	if moved["state"] == "gebaut":
		var done: Array = built().filter(func(m: Dictionary) -> bool: return m["uid"] != uid) + [moved]
		if not held_up(done) or not connected(done):
			return "Hier hätte es keinen Halt an fertigen Modulen"
	return ""


func held_up_one(list: Array, c: Vector2i) -> bool:
	return c.y == ROWS - 1 or rock(c + Vector2i(0, 1)) or not find_at(list, c + Vector2i(0, 1)).is_empty()


## Eine Mine darf schon beim Einzeichnen nur auf den Fels.
func add(type: String, c: Vector2i) -> String:
	if type in MINES and c.y < ROWS - 1 and not rock(c + Vector2i(0, 1)):
		return ""
	var uid := super.add(type, c)
	if uid != "":
		find(uid)["hit"] = 0
	return uid


func remove_problem(uid: String) -> String:
	var m := find(uid)
	if m.is_empty() or m["state"] in ["gebaut", "unterwegs"] or uid == "l0":
		return "Gelandete Module könnt ihr versetzen, aber nicht wegnehmen"
	var rest: Array = modules.filter(func(o: Dictionary) -> bool: return o["uid"] != uid)
	if not connected(rest) or not held_up(rest):
		return "Darauf oder daran steht noch etwas"
	return ""


## Alle Module kommen über den Landeplatz. [0] heißt: Der Platz ist bereit, dort steht schon etwas Fertiges.
func approaches(uid: String) -> Array:
	var m := find(uid)
	if m.is_empty():
		return []
	if uid == "l0":
		return [0]
	var list: Array = built().filter(func(o: Dictionary) -> bool: return o["uid"] != uid) + [m]
	return [0] if open() and connected(list) and held_up(list) else []


func price(uid: String) -> int:
	return int(super.price(uid) * (1.5 if steep(cell(find(uid))) else 1.0))


func spin() -> float:
	return 0.0


# --- Was ein Grundriss leistet ---------------------------------------------------------

func measure(list: Array, staff := {}, crew = {}) -> Dictionary:
	var plain: bool = crew is Dictionary
	var out := {"strom": 0, "bedarf": 0, "platz": 0, "docks": 0, "wissen": 0.0, "geld": 0.0, "tank": 0, "spin": 0.0, "off": Vector2.ZERO, "ketten": 0, "waren": 0.0, "goods": {}, "yield": {}, "dark": [], "notes": {}}
	if site == "":
		return out
	var power := {}
	for m in list:
		var need: int = types[m["type"]]["need"]
		if not plain and staff.has(m["uid"]):
			need = maxi(0, need - crew.count_pick(staff[m["uid"]], "modul", "spar"))
		power[m["uid"]] = need
		out["bedarf"] += need
		out["notes"][m["uid"]] = []
		if m["type"] == "kern":
			out["strom"] += 4
		elif m["type"] == "solar" and m.get("hit", 0) == 0:
			if lit(list, cell(m)):
				out["strom"] += 4
			else:
				out["notes"][m["uid"]].append("Kein Licht: liefert keinen Strom")
	var left: int = out["strom"]
	for m in list:
		if power[m["uid"]] > left or m.get("hit", 0) > 0:
			out["dark"].append(m["uid"])
			out["notes"][m["uid"]].append("Vom Meteoriten getroffen, bis zum Wochenende repariert" if m.get("hit", 0) > 0 else "Kein Strom")
		else:
			left -= power[m["uid"]]
	var room := "" if plain else room_of(list, staff, "emeka")
	for m in list:
		var t: Dictionary = types[m["type"]]
		var uid: String = m["uid"]
		var notes: Array = out["notes"][uid]
		out["yield"][uid] = 0.0
		if uid in out["dark"]:
			continue
		if steep(cell(m)):
			notes.append("Am Hang: Stützen kosten die Hälfte mehr")
		var noise: Array = around(list, m).filter(func(o: Dictionary) -> bool: return o["type"] in loud or o["uid"] == room)
		var f: float = FINE if m.get("fine", false) else 1.0
		if m["type"] in QUIET and not noise.is_empty():
			f -= NOISE * noise.size()
			for o in noise:
				notes.append("Lärm von nebenan: %s" % ("Emeka schnarcht" if o["uid"] == room else o["name"]))
		if (t.has("wissen") or t.has("geld")) and not plain:
			f *= crew.output(m, around(list, m), staff, notes)
		out["yield"][uid] = maxf(0.0, f)
		out["wissen"] += t.get("wissen", 0) * maxf(0.0, f)
		out["geld"] += t.get("geld", 0) * maxf(0.0, f)
		out["platz"] += t.get("seats", 0)
		match m["type"]:
			"kern":
				out["platz"] += 2
				out["docks"] += 1
				out["tank"] = 50
			"dock": out["docks"] += 1
			"wohnen": out["platz"] += maxi(0, 3 - noise.size())
	for g in GOODS:
		var n := _chain(g, list, out, staff, crew)
		out["goods"][g] = n
		out["ketten"] += int(n > 0.0)
		out["waren"] += n
	out["wissen"] = roundi(out["wissen"])
	out["geld"] = roundi(out["geld"])
	return out


## Waren je Woche aus einer Kette. Ohne crew zählt überall eine Durchschnittskraft.
func _chain(good: String, list: Array, out: Dictionary, staff: Dictionary, crew) -> float:
	var on := func(m: Dictionary) -> bool: return not m["uid"] in out["dark"]
	var plants: Array = list.filter(func(m: Dictionary) -> bool: return m["type"] == CHAINS[good][1] and on.call(m))
	var mines: Array = list.filter(func(m: Dictionary) -> bool: return m["type"] in MINES and on.call(m) and not ore(m["x"]).is_empty() and ore(m["x"])[0] == CHAINS[good][0])
	if mines.is_empty():
		for m in plants:
			out["notes"][m["uid"]].append("Wartet auf %s: Es fehlt eine Mine" % RAW[CHAINS[good][0]])
		return 0.0
	for m in mines:
		out["notes"][m["uid"]].append("Fördert %s%s" % [RAW[CHAINS[good][0]], "" if not plants.is_empty() else ", es fehlt: %s" % types[CHAINS[good][1]]["name"]])
	if plants.is_empty():
		return 0.0
	var sum := 0.0
	for m in mines:
		var near: bool = around(list, m).any(func(o: Dictionary) -> bool: return o in plants)
		if near:
			out["notes"][m["uid"]].append("Fabrik daneben: 50 % mehr")
		sum += ore(m["x"])[1] * (2.0 if m["type"] == "bergwerk" else 1.0) * (1.5 if near else 1.0) * (FINE if m.get("fine", false) else 1.0)
	if not crew is Dictionary:
		var hands: Array = (mines + plants).filter(func(m: Dictionary) -> bool: return staff.has(m["uid"]))
		if hands.is_empty():
			for m in mines + plants:
				out["notes"][m["uid"]].append("Steht still: Hier arbeitet niemand")
			return 0.0
		var work := 0.0
		for m in hands:
			work = maxf(work, crew.miner(staff[m["uid"]], m, around(list, m), staff, out["notes"][m["uid"]]))
		sum *= work * (1.5 if hands.size() > 1 else 1.0)
	return sum * (1.5 if kind == "industrie" else 1.0)


# --- Ankommen und Wochenende --------------------------------------------------------------

## Ein Modul steht auf dem Mond, off Meter neben dem Landeplatz. Wie nah, entscheidet, was es taugt. Gibt die Meldung zurück.
func land(c, player: int, uid: String, off: float) -> String:
	var m := find(uid)
	if m.is_empty() or m["state"] != "bereit":
		return ""
	var how := rating(site, off)
	m["by"] = player
	m["fine"] = how == 3
	manual += 1
	c.progs[player].stats["docks"] += 1
	c.week_log.append([player, "Auf dem Mond gelandet: %s" % m["name"]])
	c.news.append([1 - player, "Spieler %d hat auf dem Mond gelandet: %s" % [player + 1, m["name"]]])
	c.log_events.append(["module_landed", player, {"type": m["type"], "off": roundi(off), "rating": how, "week": c.week}])
	if how == 1:
		m["state"] = "unterwegs"
		c.unload(uid)
		return "%s steht %s neben dem Landeplatz. Der Rover holt es bis zum Wochenende." % [m["name"], c.km(absf(off)) if absf(off) >= 1000.0 else "%d m" % int(absf(off))]
	c.fix(uid)
	c.check_project(player, self)
	check_dilemma(c)
	return "Punktlandung! %s arbeitet dafür 10 %% besser." % m["name"] if how == 3 else "%s steht. Bis %d m am Landeplatz wäre es eine Punktlandung." % [m["name"], int(CLOSE)]


## Ketten liefern, Frachtlinien holen ab, der Rover bringt Module, und auf der Ebene fallen Meteoriten.
func week(c, staff: Dictionary, lines: Array, made: Array) -> int:
	if site == "":
		return 0
	var there := here(staff)
	var out := measure(built(), there, c.team.crew)
	if open():
		if out["geld"] > 0:
			lines.append([name, out["geld"]])
		var fresh := produce(there, c.team.crew)
		if list_text(fresh) != "":
			made.append(["Auf dem Mond hergestellt", list_text(fresh)])
		ferry(c, lines, made)
	meteor = ""
	for m in modules.duplicate():
		m["hit"] = 0
		if m["state"] == "unterwegs" and approach(m["uid"]) >= 0:
			c.fix(m["uid"])
			made.append(["Der Rover hat gebracht", m["name"]])
			c.check_project(m["by"], self)
	check_dilemma(c)
	if site == "ebene" and open():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([c.seed_value, "meteor", c.week])
		var bare: Array = built().filter(func(m: Dictionary) -> bool: return m["type"] != "kern" and find_at(built(), cell(m) - Vector2i(0, 1)).is_empty())
		if not bare.is_empty() and rng.randf() < 0.5:
			var m: Dictionary = bare[rng.randi_range(0, bare.size() - 1)]
			m["hit"] = 1
			meteor = m["name"]
			made.append(["Meteorit! Eine Woche still", m["name"]])
	return out["wissen"]


func ferry(c, lines: Array, made: Array) -> void:
	lines_fit()
	var spare: int = c.spare_money(lines)
	for i in self.lines:
		if waiting() == 0:
			break
		if spare < FERRY_COST:
			lines.append(["Mondfähre wartet: zu wenig Geld", 0])
			break
		spare -= FERRY_COST
		lines.append(["Mondfähre", -FERRY_COST])
		var cargo := take(FERRY_LOAD)
		c.store(cargo)
		made.append(["Mit der Mondfähre angekommen", list_text(cargo)])


func line_problem() -> String:
	if pickups < PICKUPS:
		return "Holt erst zweimal selbst Waren vom Mond ab, dann geht es auch automatisch"
	return "" if lines < measure(built())["docks"] else "Jede Frachtlinie braucht eine eigene Rampe"


## Was auf dem Mond liegt, baut auf dem Mond.
func stock(_c) -> Dictionary:
	return goods


## Das erste Geschenk nach dem Signal packen alle zusammen gleich auf dem Mond aus.
func unpack(c, player: int, uid: String) -> bool:
	if gifts != 1 or approach(uid) < 0:
		return false
	c.settle(player, uid)
	return true


# --- Waren ------------------------------------------------------------------------------

func waiting() -> int:
	return goods.values().reduce(func(a: int, b: int) -> int: return a + b, 0)


## Nimmt bis zu so viele Waren vom Stapel, das Wertvollste zuerst.
func take(limit: int) -> Dictionary:
	var out := {}
	for g in ["schmuck", "bauteile", "treibstoff"]:
		var n: int = mini(goods[g], limit)
		if n > 0:
			out[g] = n
			goods[g] -= n
			limit -= n
	return out


func put(what: Dictionary) -> void:
	for g in what:
		goods[g] += int(what[g])


static func list_text(what: Dictionary) -> String:
	return ", ".join(what.keys().filter(func(g: String) -> bool: return what[g] > 0).map(func(g: String) -> String: return "%d %s" % [what[g], GOOD_NAMES[g]]))


## Die Produktion einer Woche, ganze Waren. Der Rest wird nächste Woche fertig.
func produce(staff: Dictionary, crew) -> Dictionary:
	var made: Dictionary = measure(built(), staff, crew)["goods"]
	var out := {}
	for g in made:
		var sum: float = part.get(g, 0.0) + made[g]
		part[g] = sum - floorf(sum)
		out[g] = int(sum)
	put(out)
	return out


# --- Boden zum Landen. d = Meter rechts vom Landeplatz -------------------------------------------

static func pad_pos(where: String) -> float:
	return wrapf(PI / 2.0 - SITES[where]["angle"], -PI, PI) * MOON


## Höhe des Bodens über der glatten Mondkugel.
static func height(where: String, d: float) -> float:
	var g: Array = SITES[where]["ground"]
	var u := d + PAD
	if where == "hoehle":
		if absf(d) < PIT_HALF:
			return -PIT
		return -PIT * (1.0 - clampf((absf(d) - PIT_HALF) / 4.0, 0.0, 1.0))
	if absf(u) < COLS * CELL * 0.5:
		return (g[3] - g[int(u / CELL + COLS * 0.5)]) * CELL
	if u > 0.0 and d < -22.0:
		return lerpf((g[3] - g[6]) * CELL, 0.0, (u - COLS * CELL * 0.5) / (PAD - 22.0 - COLS * CELL * 0.5))
	var away := d - 22.0 if d > 0.0 else -COLS * CELL * 0.5 - u
	if away < 0.0:
		return 0.0
	var fade := 1.0 - smoothstep(500.0, 1500.0, away)
	var start: float = (g[3] - g[0]) * CELL * exp(-away / 30.0) if d < 0.0 else 0.0
	if where == "suedpol":
		return start + (15.0 * (1.0 - cos(away / 21.0)) + 9.0 * sin(away / 57.0) * smoothstep(0.0, 60.0, away)) * fade
	return start + 1.1 * sin(away / 24.0) * fade


## Steigung nach rechts als Winkel.
static func slope(where: String, d: float) -> float:
	return atan2(height(where, d + 1.2) - height(where, d - 1.2), 2.4)


## Wie gut die Landung war: 3 Punktlandung, 2 nah, 1 holt der Rover, 0 zu weit. In die Höhle muss man wirklich hinein.
static func rating(where: String, d: float) -> int:
	d = absf(d)
	if where == "hoehle" and d > PIT_HALF:
		return 1 if d < FAR else 0
	return 3 if d <= CLOSE else (2 if d <= NEAR else (1 if d < FAR else 0))


## Kästen der fertigen Module für den Zusammenstoß: Mitte in Metern [rechts vom Landeplatz, über der Mondkugel]
func boxes() -> Array:
	if site == "" or site == "hoehle":
		return []
	return built().map(func(m: Dictionary) -> Vector2: return Vector2((m["x"] - 3) * CELL - PAD, (core().y - m["y"] + 0.5) * CELL))


func to_dict() -> Dictionary:
	var out := super.to_dict()
	out.merge({"site": site, "goods": goods, "part": part, "pickups": pickups})
	return out


func from_dict(d: Dictionary) -> void:
	site = d.get("site", "")
	super.from_dict(d)
	for m in modules:
		m["hit"] = int(m.get("hit", 0))
	for g in GOODS:
		goods[g] = int(d.get("goods", {}).get(g, 0))
	part = d.get("part", {})
	pickups = int(d.get("pickups", 0))
	dilemma_state = d.get("dilemma", d.get("signal", ""))      # hieß in den ersten Ständen mit Regeln 12 noch signal
