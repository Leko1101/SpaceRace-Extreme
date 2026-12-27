extends RefCounted
## Persönlicher Stand eines Spielers: Baupläne, angeheftete Aufträge, Statistik.
## Konto, Forschung und alles andere Gemeinsame steht in team.gd. Zum Lesen reicht dieses Objekt es durch.

const Parts = preload("res://scripts/parts.gd")
const Team = preload("res://scripts/team.gd")
const Fusion = preload("res://scripts/production/mars.gd")

const MAX_SLOTS := 16
const BLUEPRINTS := 5
const NET_SIZE := Team.NET_SIZE
const HOPPER := ["kapsel", "schirm", "messgeraet", "tank_m", "funke"]
const ORBITER := ["kapsel", "schirm", "messgeraet", "tank_m", "funke", "trenner", "tank_m", "tank_m", "merkur"]
const STATS := {"flights": 0, "landed": 0, "crashed": 0, "contracts": 0, "money": 0, "docks": 0, "sats": 0}

var team: Team
var blueprints: Array = []
var slot := 0
var pins: Array = []                # angeheftete Aufträge für die Fluganzeige
var stats := STATS.duplicate()
var best_alt := 0.0
var moon_fuel := false              # der nächste Start tankt Treibstoff vom Mond
var from_yard := false              # der nächste Start beginnt an der Raumwerft, schon im Orbit

var money: int:
	get:
		return team.money
	set(value):
		team.money = value
var wissen: int:
	get:
		return team.wissen
	set(value):
		team.wissen = value
var earned: int:
	get:
		return team.earned
	set(value):
		team.earned = value
var levels: Dictionary:
	get:
		return team.levels
	set(value):
		team.levels = value
var milestones: Dictionary:
	get:
		return team.milestones
	set(value):
		team.milestones = value
var zones: Dictionary:
	get:
		return team.zones
	set(value):
		team.zones = value
var sats: int:
	get:
		return team.sats
	set(value):
		team.sats = value
var sat_orbits: Array:
	get:
		return team.sat_orbits
	set(value):
		team.sat_orbits = value
var forged: int:
	get:
		return team.forged
	set(value):
		team.forged = value
var salvage_week: int:
	get:
		return team.salvage_week
	set(value):
		team.salvage_week = value
var items: Dictionary:
	get:
		return team.items
	set(value):
		team.items = value
var flights: int:
	get:
		return stats["flights"]
	set(value):
		stats["flights"] = value
var stack: Array:
	get:
		return blueprints[slot]
	set(value):
		blueprints[slot] = value


func _init(shared: Team) -> void:
	team = shared
	blueprints = [ORBITER.duplicate(), HOPPER.duplicate()]
	while blueprints.size() < BLUEPRINTS:
		blueprints.append(HOPPER.duplicate())


func level(id: String) -> int:
	return team.level(id)


## Darf das Teil in eine Rakete? Mit Prototypen auch manches, was noch nicht erforscht ist, siehe launch_problem().
func has_part(id: String) -> bool:
	return team.has_part(id) or level("prototyp") > 0 and Parts.is_prototype(id)


func owns(base: String) -> bool:
	return team.owns(base)


func add_money(amount: int) -> void:
	team.add_money(amount)


func pad_limit() -> float:
	return team.pad_limit()


func add_sat(body: int, alt: float, value := 1.0, start := 0.0, player := 0) -> int:
	stats["sats"] += 1
	return team.add_sat(body, alt, value, start, player)


func net_size() -> int:
	return team.net_size()


func sats_in_net() -> int:
	return team.sats_in_net()


func weekly_sat_income() -> int:
	return team.weekly_sat_income()


## Leerer Text heißt: startklar.
func launch_problem() -> String:
	for id in stack:
		if not has_part(id):
			return "%s ist noch nicht erforscht" % Parts.part(id)["name"]
	var fresh := stack.filter(func(id: String) -> bool: return not team.has_part(id))
	if fresh.size() > 1:
		return "Nur ein Prototyp je Rakete: %s oder %s" % [Parts.part(fresh[0])["name"], Parts.part(fresh[1])["name"]] if fresh[0] != fresh[1] else "Nur ein Prototyp je Rakete, nicht zweimal %s" % Parts.part(fresh[0])["name"]
	var cargo := modules_aboard()
	if cargo.size() > 1:
		return "Nur ein Modul je Flug"
	if moon_fuel and team.goods["treibstoff"] <= 0:
		return "Kein Treibstoff vom Mond mehr da, schaltet ihn ab"
	if cargo.size() == 1 and team.home(cargo[0]).approach(cargo[0]) < 0:
		return "Der Platz für dieses Modul ist gerade nicht erreichbar"
	var segs := Parts.build_segments(stack, levels)
	for i in range(segs.size() - 1, -1, -1):        # wie in der Werkstatt von unten gezählt
		if Parts.crowded(segs[i]):
			var most := Parts.engines_fit(segs[i])
			return "Stufe %d: höchstens %d Triebwerk%s nebeneinander" % [segs.size() - i, most, "" if most == 1 else "e"]
	if not from_yard and Parts.total_mass(segs) > pad_limit() + 0.0001:
		return "Zu schwer für die Startrampe"
	var bottom: Dictionary = segs[-1]
	if (bottom["engines"].is_empty() or Parts.seg_fuel(bottom) <= 0.0) and bottom["boosters"] == 0:
		return "Unterste Stufe braucht Triebwerk und Tank"
	if not from_yard and Parts.stage_stats(stack, levels)[0]["twr"] <= 1.05:
		return "Zu wenig Schub zum Abheben"
	return ""


## Forschung samt Mondtreibstoff im Tank, für Werkstatt und Start.
func ship_levels() -> Dictionary:
	var out := levels.duplicate()
	if moon_fuel:
		out["sparsam"] = out.get("sparsam", 0.0) + fuel_bonus()
	return out


## So viel weiter kommt der nächste Start mit einem Stück Treibstoff. Fusionstreibstoff vom Mars wird zuerst getankt.
func fuel_bonus() -> float:
	return (0.12 if team.base.kind == "forschung" else 0.08) * (team.projects["mars"].FUSION_VALUE if Fusion.left(team) > 0 else 1)


## Module im aktuellen Bauplan.
func modules_aboard() -> Array:
	return stack.filter(func(id: String) -> bool: return Parts.base_of(id) == "modul")


## Schreibt Rekorde und erste Male dem Team gut und gibt die Zeilen für die Abrechnung zurück.
func settle_flight(alt: float, flags: Dictionary) -> Array:
	stats["flights"] += 1
	best_alt = maxf(best_alt, alt)
	var lines: Array = []
	if alt > team.best_alt:
		var record := int(45.0 * (log(1.0 + alt / 500.0) - log(1.0 + team.best_alt / 500.0)))
		team.best_alt = alt
		if record > 0:
			add_money(record)
			lines.append(["Neuer Höhenrekord", "+%d €" % record])
	for m in Parts.MILESTONES:
		if milestones.has(m["id"]):
			continue
		var reached: bool = alt >= m["alt"] if m.has("alt") else flags.has(m["id"])
		if reached:
			milestones[m["id"]] = true
			add_money(m["money"])
			lines.append(["Erstmals: " + m["name"], "+%d €" % m["money"]])
	return lines + _branch_gains(flags)


# --- Forschung in den Zweigen der Richtungen ------------------------------------------------

## Richtungen, in denen ihr schon ein Projekt begonnen habt. Folgt aus den Projekten und steht deshalb nicht eigens im Spielstand.
func branches() -> Array:
	var out: Array = []
	for p in team.projects.values():
		for kind in p.finished.map(func(f: Array) -> String: return f[0]) + [p.kind, p.project.get("kind", "")]:
			if kind != "" and not kind in out:
				out.append(kind)
	return out


## Warum diese Forschung noch gesperrt ist. Leerer Text heißt: Ihr könnt sie kaufen, wenn das Konto reicht.
func research_problem(r: Dictionary) -> String:
	if r.has("branch") and not r["branch"] in branches():
		return "Erst mit einem Projekt der Richtung %s" % r["branch"].capitalize()
	if r.has("after") and level(r["after"]) == 0:
		return "Erst %s erforschen" % Parts.research(r["after"])["name"]
	return ""


## Dieselbe Forschung zu dem, was sie euch kostet, für campaign.price() und campaign.buy(): Eigenbau tauscht bei Teilen Geld gegen Wissen.
func offer(r: Dictionary) -> Dictionary:
	if level("eigenbau") == 0 or not r.get("part", false):
		return r
	return r.merged({"costs": r["costs"].map(func(c: Array) -> Array: return [int(c[0] * Parts.OWN_MONEY), ceili(c[1] * Parts.OWN_SCIENCE)])}, true)


## Was die Zweige nach einem Flug bringen: Bauteile und Unterricht. flags sind die des Schiffs.
func _branch_gains(flags: Dictionary) -> Array:
	var lines: Array = []
	if level("serienbau") > 0 and ["dock_module", "ring_module", "module_down", "mars_down", "swarm_out"].any(func(f: String) -> bool: return flags.has(f)):
		var pile: Dictionary = team.base.goods if flags.has("module_down") else team.goods
		pile["bauteile"] += Parts.SERIES
		lines.append(["Serienbau", "+%d Bauteil" % Parts.SERIES])
	# dock_netz gibt es nur mit Fracht, ein Modul setzt es nicht
	if level("container") > 0 and flags.has("dock_netz"):
		team.goods["bauteile"] += Parts.CONTAINER
		lines.append(["Container", "+%d Bauteile" % Parts.CONTAINER])
	if level("bordschule") > 0 and flags.has("dock_station"):
		var pupils := team.crew.members.filter(func(id: String) -> bool: return team.crew.jobs[id] != "" and not team.crew.jobs[id].begins_with("flug"))
		for id in pupils:
			team.crew.xp[id]["modul"] += 1
		if not pupils.is_empty():
			lines.append(["Bordschule", "1 Person lernt dazu" if pupils.size() == 1 else "%d Leute lernen dazu" % pupils.size()])
	return lines


## Verlorenes Spezialteil in den eigenen Bauplänen durch das normale Teil ersetzen.
func drop_item(uid: String) -> void:
	var base := Parts.base_of(uid)
	for b in blueprints:
		var i: int = b.find(uid)
		if i < 0:
			continue
		if has_part(base):
			b[i] = base
		else:
			b.remove_at(i)


func to_dict() -> Dictionary:
	return {"blueprints": blueprints, "slot": slot, "pins": pins, "stats": stats, "best_alt": best_alt, "moon_fuel": moon_fuel, "from_yard": from_yard}


func from_dict(d: Dictionary) -> void:
	pins = d.get("pins", [])
	best_alt = float(d.get("best_alt", 0.0))
	moon_fuel = d.get("moon_fuel", false)
	from_yard = d.get("from_yard", false)
	slot = clampi(int(d.get("slot", 0)), 0, BLUEPRINTS - 1)
	var raw: Dictionary = d.get("stats", {})
	for k in STATS:
		stats[k] = int(raw.get(k, 0))
	var saved: Array = d.get("blueprints", [])
	for i in mini(saved.size(), BLUEPRINTS):
		var clean: Array = []
		for id in saved[i]:
			if Parts.PARTS.has(id) and id != "modul" or items.has(id) or team.is_module(id):
				clean.append(id)
		if not clean.is_empty() and Parts.base_of(clean[0]) in ["kapsel", "kapsel_l", "sonde"]:
			blueprints[i] = clean
