extends RefCounted
## Alles, was beiden zusammen gehört: Konto, Forschung, Spezialteile, Satelliten und Rekorde.
## Persönliches (Baupläne, angeheftete Aufträge, Statistik) steht in progress.gd.

const Parts = preload("res://scripts/parts.gd")
const Station = preload("res://scripts/station.gd")
const Base = preload("res://scripts/base.gd")
const Crew = preload("res://scripts/crew.gd")

const NET_SIZE := 3                 # so viele Satelliten auf ähnlicher Höhe bilden ein Netz
const NET_SPREAD := 0.15
const NET_BONUS := 0.5
## Damit startet jede Runde: Eine zweistufige Rakete in den Orbit geht sofort.
const START_LEVELS := {"schirm": 1, "tank_m": 1, "trenner": 1, "merkur": 1, "rampe": 2}
const START_MONEY := 300

var money := START_MONEY
var wissen := 0
var earned := 0                     # insgesamt verdient, für die Auswertung
var levels := START_LEVELS.duplicate()
var milestones := {}
var zones := {}
var best_alt := 0.0
var sats := 0
var sat_orbits: Array = []          # je Satellit [Himmelskörper, mittlere Höhe, Ertrag, Winkel zur Weltzeit 0, Spieler]
var forged := 0                     # geschmiedete Teile, für eindeutige Kennungen
var salvage_week := 0               # Woche des letzten Fundstücks vom Wrack
var goods := {"treibstoff": 0, "bauteile": 0, "schmuck": 0}   # Waren zu Hause. Was noch auf dem Mond liegt, steht in base.goods
var station := Station.new()
var base := Base.new()
var crew := Crew.new()
var items := {}                     # Spezialteile: uid -> Daten


func level(id: String) -> int:
	return int(levels.get(id, 0))


func has_part(id: String) -> bool:
	return items.has(id) or is_module(id) or id in Parts.START_PARTS or level(id) > 0


## Wohin dieses Modul gehört: auf die Station oder auf den Mond.
func home(uid: String) -> Station:
	return base if uid.begins_with(base.prefix) else station


## Ein gebautes Modul, das in der Werkstatt auf seinen Flug wartet?
func is_module(id: String) -> bool:
	return station.is_ready(id) or base.is_ready(id)


## Hat das Teil in irgendeiner Form, auch nur als Spezialteil.
func owns(base: String) -> bool:
	return has_part(base) or items.values().any(func(i: Dictionary) -> bool: return i["base"] == base)


func add_money(amount: int) -> void:
	money += amount
	earned += amount


func pad_limit() -> float:
	return Parts.PAD_LIMIT[level("rampe")]


func weekly_sat_income() -> int:
	var sum := 0.0
	for i in sat_orbits.size():
		sum += sat_orbits[i][2] * (1.0 + NET_BONUS if group_size(i) >= NET_SIZE else 1.0)
	return int(90.0 * pow(sum, 0.85))


func add_sat(body: int, alt: float, value := 1.0, start := 0.0, player := 0) -> int:
	sats += 1
	sat_orbits.append([body, alt, value, start, player])
	return group_size(sat_orbits.size() - 1)


## Wie viele Satelliten auf ähnlicher Höhe kreisen, diesen eingeschlossen.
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


func to_dict() -> Dictionary:
	return {
		"money": money, "wissen": wissen, "earned": earned, "levels": levels, "milestones": milestones, "zones": zones, "best_alt": best_alt,
		"sats": sats, "sat_orbits": sat_orbits, "forged": forged, "salvage_week": salvage_week, "goods": goods, "items": items,
		"station": station.to_dict(), "base": base.to_dict(), "crew": crew.to_dict(),
	}


func from_dict(d: Dictionary) -> void:
	money = int(d.get("money", 0))
	wissen = int(d.get("wissen", 0))
	earned = int(d.get("earned", 0))
	best_alt = float(d.get("best_alt", 0.0))
	sats = int(d.get("sats", 0))
	sat_orbits = d.get("sat_orbits", [])
	for i in sat_orbits.size():      # Stände ohne Weltzeit kennen Ort und Spieler nicht
		var o: Array = sat_orbits[i]
		sat_orbits[i] = [int(o[0]), o[1], o[2], o[3] if o.size() > 3 else i * 2.4, int(o[4]) if o.size() > 4 else 0]
	forged = int(d.get("forged", 0))
	salvage_week = int(d.get("salvage_week", 0))
	for g in goods:
		goods[g] = int(d.get("goods", {}).get(g, 0))
	goods["bauteile"] += 2 * int(d.get("supplies", 0))      # Stände der Etappe 3: Fracht auf Lager
	items = d.get("items", {})
	station = Station.new()
	station.from_dict(d.get("station", {}))
	base = Base.new()
	base.from_dict(d.get("base", {}))
	crew = Crew.new()
	crew.from_dict(d.get("crew", {}))
	milestones = d.get("milestones", {})
	zones = d.get("zones", {})
	levels = {}
	var raw: Dictionary = d.get("levels", {})
	for k in raw:
		levels[k] = int(raw[k])
