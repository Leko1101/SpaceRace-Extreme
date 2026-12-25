extends RefCounted
## Fortschritt eines Spielers: Geld, Wissen, Forschung, Baupläne, Meilensteine.

const Parts = preload("res://scripts/parts.gd")

const MAX_SLOTS := 16
const BLUEPRINTS := 5
const NET_SIZE := 3                 # so viele Satelliten auf ähnlicher Höhe bilden ein Netz
const NET_SPREAD := 0.15
const NET_BONUS := 0.5
const STARTER := ["kapsel", "messgeraet", "tank_s", "funke"]

var money := 0
var wissen := 0
var earned := 0                     # insgesamt verdient, für Förderung und Auswertung
var levels := {}
var blueprints: Array = []
var slot := 0
var milestones := {}
var zones := {}
var pins: Array = []                # angeheftete Aufträge für die Fluganzeige
var flights := 0
var best_alt := 0.0
var sats := 0
var sat_orbits: Array = []          # je Satellit [Himmelskörper, mittlere Höhe, Ertrag]
var forged := 0                     # geschmiedete Teile, für eindeutige Kennungen
var salvage_week := 0               # Woche des letzten Fundstücks vom Wrack
var supplies := 0
var items := {}                     # Spezialteile: uid -> Daten

var stack: Array:
	get:
		return blueprints[slot]
	set(value):
		blueprints[slot] = value


func _init() -> void:
	for i in BLUEPRINTS:
		blueprints.append(STARTER.duplicate())


func level(id: String) -> int:
	return int(levels.get(id, 0))


func has_part(id: String) -> bool:
	return items.has(id) or id in Parts.START_PARTS or level(id) > 0


## Hat das Teil in irgendeiner Form, auch nur als Spezialteil.
func owns(base: String) -> bool:
	return has_part(base) or items.values().any(func(i: Dictionary) -> bool: return i["base"] == base)


func add_money(amount: int) -> void:
	money += amount
	earned += amount


func pad_limit() -> float:
	return Parts.PAD_LIMIT[level("rampe")]


## So oft je Woche schafft die Bodencrew einen zweiten Start am selben Tag.
func extra_starts() -> int:
	return [0, 2, 4, 7][level("crew")]


func weekly_sat_income() -> int:
	var sum := 0.0
	for i in sat_orbits.size():
		sum += sat_orbits[i][2] * (1.0 + NET_BONUS if group_size(i) >= NET_SIZE else 1.0)
	return int(90.0 * pow(sum, 0.85))


func add_sat(body: int, alt: float, value := 1.0) -> int:
	sats += 1
	sat_orbits.append([body, alt, value])
	return group_size(sat_orbits.size() - 1)


## Wie viele eigene Satelliten auf ähnlicher Höhe kreisen, diesen eingeschlossen.
func group_size(i: int) -> int:
	var n := 0
	for o in sat_orbits:
		if int(o[0]) == int(sat_orbits[i][0]) and absf(o[1] - sat_orbits[i][1]) <= maxf(5000.0, NET_SPREAD * maxf(o[1], sat_orbits[i][1])):
			n += 1
	return n


## Größe des größten Netzes.
func net_size() -> int:
	var best := 0
	for i in sat_orbits.size():
		best = maxi(best, group_size(i))
	return best


func sats_in_net() -> int:
	return range(sat_orbits.size()).filter(func(i: int) -> bool: return group_size(i) >= NET_SIZE).size()


func has_module(level_needed: int) -> bool:
	return supplies >= level_needed


func weekly_science() -> int:
	return (10 if has_module(1) else 0) + (14 if has_module(4) else 0)


func hotel_income() -> int:
	return 300 if has_module(3) else 0


## Leerer Text heißt: startklar.
func launch_problem() -> String:
	for id in stack:
		if not has_part(id):
			return "%s ist noch nicht erforscht" % Parts.part(id)["name"]
	var segs := Parts.build_segments(stack, levels)
	if Parts.total_mass(segs) > pad_limit() + 0.0001:
		return "Zu schwer für die Startrampe"
	var bottom: Dictionary = segs[-1]
	if (bottom["engines"].is_empty() or Parts.seg_fuel(bottom) <= 0.0) and bottom["boosters"] == 0:
		return "Unterste Stufe braucht Triebwerk und Tank"
	if Parts.stage_stats(stack, levels)[0]["twr"] <= 1.05:
		return "Zu wenig Schub zum Abheben"
	return ""


## Schreibt persönliche Meilensteine gut und gibt die Zeilen für die Abrechnung zurück.
func settle_flight(alt: float, flags: Dictionary) -> Array:
	flights += 1
	var lines: Array = []
	if alt > best_alt:
		var record := int(45.0 * (log(1.0 + alt / 500.0) - log(1.0 + best_alt / 500.0)))
		best_alt = alt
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
	return lines


## Verlorenes Spezialteil in allen Bauplänen durch das normale Teil ersetzen.
func lose_item(uid: String) -> void:
	var base := Parts.base_of(uid)
	items.erase(uid)
	for b in blueprints:
		var i: int = b.find(uid)
		if i < 0:
			continue
		if has_part(base):
			b[i] = base
		else:
			b.remove_at(i)


func to_dict() -> Dictionary:
	return {
		"money": money, "wissen": wissen, "earned": earned, "levels": levels, "blueprints": blueprints, "slot": slot,
		"milestones": milestones, "zones": zones, "pins": pins, "flights": flights, "best_alt": best_alt,
		"sats": sats, "sat_orbits": sat_orbits, "forged": forged, "salvage_week": salvage_week, "supplies": supplies, "items": items,
	}


func from_dict(d: Dictionary) -> void:
	money = int(d.get("money", 0))
	wissen = int(d.get("wissen", 0))
	earned = int(d.get("earned", 0))
	flights = int(d.get("flights", 0))
	best_alt = float(d.get("best_alt", 0.0))
	sats = int(d.get("sats", 0))
	supplies = int(d.get("supplies", 0))
	forged = int(d.get("forged", 0))
	salvage_week = int(d.get("salvage_week", 0))
	sat_orbits = d.get("sat_orbits", [])
	while sat_orbits.size() < sats:      # ältere Spielstände kennen die Bahnen nicht
		sat_orbits.append([-1 - sat_orbits.size(), 0.0, 1.0])
	items = d.get("items", {})
	milestones = d.get("milestones", {})
	zones = d.get("zones", {})
	pins = d.get("pins", [])
	slot = clampi(int(d.get("slot", 0)), 0, BLUEPRINTS - 1)
	levels = {}
	var raw: Dictionary = d.get("levels", {})
	for k in raw:
		levels[k] = int(raw[k])
	var saved: Array = d.get("blueprints", [])
	for i in mini(saved.size(), BLUEPRINTS):
		var clean: Array = []
		for id in saved[i]:
			if Parts.PARTS.has(id) or items.has(id):
				clean.append(id)
		if not clean.is_empty() and Parts.base_of(clean[0]) in ["kapsel", "kapsel_l", "sonde"]:
			blueprints[i] = clean
