extends "res://scripts/challenges/challenge.gd"
## Die Landung an der Mondbasis: echtes Gelände um den Landeplatz, Ansagen für Abstieg und Heimflug, Tanken und Waren an Bord.

const Base = preload("res://scripts/projects/moonbase.gd")
const Bodies = preload("res://scripts/bodies.gd")
const Parts = preload("res://scripts/parts.gd")

const READY := true
const MOND := Bodies.MOND
const TERRAIN := 2500.0              # so weit um den Landeplatz ist der Boden nicht glatt

var site := ""                       # Ort der Basis, "" solange es keine gibt
var moon := Callable()               # fragt die Basis: moon() -> {"open", "boxes", "tank"}
var cargo := {}                      # Waren vom Mond an Bord
var miss := INF                      # so viele Meter neben dem Landeplatz träfe die Bahn ohne Schub auf, INF = gar nicht


func begin(_s, view) -> void:
	site = view.camp.team.base.site
	moon = view.camp.moon_info


func ground(s) -> float:
	var d := site_gap(s)
	return Base.height(site, d) if absf(d) < TERRAIN else 0.0


func slope(s) -> float:
	var d := site_gap(s)
	return Base.slope(site, d) if absf(d) < TERRAIN else 0.0


## Waren gibt das Schiff auch an der Station ab.
func wants(_s, id: String) -> bool:
	return id == "station" and not cargo.is_empty()


func arrive(s, id: String) -> bool:
	if wants(s, id):
		s.events.append("goods_home")
	return false


func marks(s) -> Array:
	var out: Array = []
	if not s.has_computer():
		return out
	for k in [["Bremspunkt Mondbasis", landing_burn(s)], ["Heimflug", home_burn(s)]]:
		if not k[1].is_empty():
			out.append([k[0], s.t + k[1][0] - 4.0])
	return out


func forecast(_s, b: int, px: float, py: float) -> void:
	miss = gap_at(px, py) if b == MOND and site != "" else INF


## Meter rechts vom Landeplatz der Mondbasis. INF, wenn es hier keinen gibt.
func site_gap(s) -> float:
	if s.body != MOND or site == "":
		return INF
	return gap_at(s.x, s.y)


func gap_at(px: float, py: float) -> float:
	return wrapf(PI / 2.0 - atan2(py, px) - (PI / 2.0 - Base.SITES[site]["angle"]), -PI, PI) * Bodies.radius(MOND)


## Steht das Schiff so nah an der offenen Basis, dass sie es betanken und beladen kann?
func at_base(s) -> bool:
	return s.grounded and s.flags.has("at_base") and moon.is_valid() and moon.call()["open"] and Base.rating(site, site_gap(s)) >= 2


const DIVE := -5000.0                # so tief unter den Boden zielt die Bahn zur Mondbasis

## Umlauf um den Mond in Rechenform: [Radius, Winkel, Drehsinn, Winkeltempo], [] ohne ruhige Bahn.
func _moon_ring(s) -> Array:
	if s.body != MOND or s.grounded:
		return []
	var o: Array = s.orbit()
	if o[1] < 1500.0 or o[0] > 90000.0 or o[2] > 0.35:
		return []
	var r: float = (o[0] + o[1]) * 0.5 + Bodies.radius(MOND)
	return [r, atan2(s.y, s.x), signf(s.x * s.vy - s.y * s.vx), sqrt(Bodies.mu(MOND) / (r * r * r))]


## Wann und wie stark bremsen, damit die Bahn am Landeplatz auftrifft: [Sekunden, m/s]. Die letzten Meter bleiben Handarbeit.
func landing_burn(s) -> Array:
	var ring := _moon_ring(s)
	if ring.is_empty() or site == "":
		return []
	var ra: float = ring[0]
	var rp := Bodies.radius(MOND) + DIVE
	var e := (ra - rp) / (ra + rp)
	var p := rp * (1.0 + e)
	var travel := PI - acos(clampf((p / Bodies.radius(MOND) - 1.0) / e, -1.0, 1.0))
	var dv := sqrt(Bodies.mu(MOND) / ra) - sqrt(2.0 * Bodies.mu(MOND) * rp / (ra * (ra + rp)))
	var way: float = fposmod((Base.SITES[site]["angle"] - ring[1]) * ring[2] - travel, TAU)
	return [maxf(0.0, way / ring[3] - dv / maxf(s._full_accel(), 0.5) * 0.5), dv]


## Vom Mondorbit nach Hause: Wann und wie viel in Flugrichtung, damit die Bahn knapp in die Lufthülle führt.
func home_burn(s) -> Array:
	var ring := _moon_ring(s)
	if ring.is_empty():
		return []
	var r: float = ring[0]
	var low := Bodies.radius(Bodies.ERDE) + 9000.0
	var slow := sqrt(2.0 * Bodies.mu(Bodies.ERDE) * low / (Bodies.dist(MOND) * (Bodies.dist(MOND) + low)))
	var out := absf(Bodies.LIST[MOND]["omega"]) * Bodies.dist(MOND) - slow
	var v := sqrt(out * out + 2.0 * Bodies.mu(MOND) * (1.0 / r - 1.0 / Bodies.soi(MOND)))
	var e := maxf(r * v * v / Bodies.mu(MOND) - 1.0, 1.01)
	var turn := acos(clampf(-1.0 / e, -1.0, 1.0))
	# Dorthin muss das Schiff den Mond verlassen: gegen dessen Flugrichtung, wenn es am Rand ankommt
	var leave := Bodies.soi(MOND) / maxf(out * 1.15, 1.0)
	var m: Array = s.moon_state(s.now() + leave)
	var goal := atan2(-m[3], -m[2])
	var way := fposmod((goal - ring[1]) * ring[2] - turn, TAU)
	var dv: float = v - sqrt(Bodies.mu(MOND) / r)
	return [maxf(0.0, way / ring[3] - dv / maxf(s._full_accel(), 0.5) * 0.5), dv]


## Am Mond: wie stark am tiefsten Punkt gebremst werden muss, um im Orbit zu bleiben.
func plan(s) -> Array:
	if s.body != MOND:
		return []
	var r: float = s.radius()
	var energy: float = 0.5 * s.speed() * s.speed() - Bodies.mu(MOND) / r
	var low: float = s.orbit()[1] + Bodies.radius(MOND)
	if energy < 0.0 and s.orbit()[0] < Bodies.soi(MOND) * 0.5:
		var home: bool = not cargo.is_empty() or s.flags.has("at_base")
		var burn := home_burn(s) if home else landing_burn(s)
		if burn.is_empty():
			return []
		var what := "in Flugrichtung" if home else "gegen die Flugrichtung bremsen"
		if burn[0] < 3.0:
			return ["JETZT %d m/s %s" % [int(burn[1]), what], "Lage %s. Danach auf der Karte nachbessern." % ("Prograd" if home else "Retrograd"), true]
		return ["%s in %d:%02d" % ["Heimflug" if home else "Abstieg zur Mondbasis", int(burn[0]) / 60, int(burn[0]) % 60], "Dann %d m/s %s. Du hast noch %d m/s." % [int(burn[1]), what, int(s.delta_v())], false]
	if low < Bodies.radius(MOND):
		return ["Kurs trifft den Mond", "Zum Vorbeifliegen kurz Schub in Lage Senkrecht geben.", false] if s.altitude() > 30000.0 else []
	var dv := sqrt(2.0 * (energy + Bodies.mu(MOND) / low)) - sqrt(Bodies.mu(MOND) / low)
	var near := r < low * 1.05
	return ["JETZT gegen die Flugrichtung bremsen" if near else "Mondorbit: am tiefsten Punkt %d m/s bremsen" % int(dv), "Lage Retrograd, bis die Bahn auf der Karte geschlossen ist.", near]


## In der Nähe der Basis geht der Flug weiter: ausladen, tanken, Waren laden, wieder starten. Anderswo endet er.
func landed(s) -> bool:
	if s.body != MOND or site == "":
		return false
	var d := site_gap(s)
	if Base.rating(site, d) == 0:
		return false
	s.flags["at_base"] = true
	var uid: String = s.find_payload("modul")
	if uid != "" and Parts.part(uid)["place"] == "l":
		s.remove_payload("modul")
		s.flags["module_down"] = uid
		s.flags["module_off"] = d
		s.events.append("module_down")
	refuel(s, false)
	s.events.append("moon_base")
	return true


## Die Basis füllt die laufende Stufe halb, mit einem Treibstoff aus eigener Herstellung ganz.
func refuel(s, full: bool) -> void:
	var seg: Dictionary = s.bottom()
	if not at_base(s) or seg["engines"].is_empty():
		return
	var part: float = 1.0 if full else moon.call()["tank"] / 100.0
	if seg["fuel"] < seg["fuel_max"] * part:
		seg["fuel"] = seg["fuel_max"] * part
		seg["gas"] = seg["gas_max"]
		s.events.append("moon_fuel")


func cargo_count() -> int:
	return cargo.values().reduce(func(a: int, b: int) -> int: return a + b, 0)


func add_cargo(s, what: Dictionary) -> void:
	for g in what:
		cargo[g] = cargo.get(g, 0) + int(what[g])
		s.segs[0]["dry"] += int(what[g]) * Base.GOOD_MASS


func drop_cargo(s) -> Dictionary:
	var out := cargo
	s.segs[0]["dry"] -= cargo_count() * Base.GOOD_MASS
	cargo = {}
	return out


## Seitlich gegen Fels: langsam prallt das Schiff ab, schnell zerschellt es.
func wall(s) -> bool:
	if site_gap(s) == INF:
		return false
	var up: Vector2 = Vector2(s.x, s.y).normalized()
	var right := Vector2(up.y, -up.x)
	var side: float = s.vx * right.x + s.vy * right.y
	if absf(side) > 4.0 + s.soft:
		s.flags["wall"] = true
		s.outcome = "crash"
		return true
	# zurück zur Mitte des Schachts
	var back := -signf(site_gap(s))
	var push := back * absf(side) * 0.4 - side
	s.x += right.x * back * 0.6
	s.y += right.y * back * 0.6
	s.vx += right.x * push
	s.vy += right.y * push
	if absf(side) > 0.3:
		s.events.append("dock_bump")
	return true


## Auf die eigene Basis gestürzt? Wer schnell ist, überspringt in einem Schritt ein ganzes Modul, deshalb zählt der Weg dazwischen mit.
func check(s, dt: float) -> void:
	var d := site_gap(s)
	if absf(d) > 150.0 or s.altitude() > 60.0 or not moon.is_valid():
		return
	var up := Vector2(s.x, s.y).normalized()
	var side: float = s.vx * up.y - s.vy * up.x
	var n := maxi(1, ceili(s.speed() * dt / (Base.CELL * 0.5)))
	for i in n:
		var back := dt * i / n
		for b in moon.call()["boxes"]:
			if absf(d - side * back - b.x) < Base.CELL * 0.5 and s.altitude() - s.vertical_speed() * back < b.y + Base.CELL * 0.5:
				s.impact_speed = s.speed()
				s.flags["hit_base"] = true
				s.outcome = "crash"
				return


func loss(s) -> Array:
	if s.flags.has("hit_base"):
		return ["Auf die Basis gestürzt", "der Landeplatz liegt rechts daneben", " auf eurer Mondbasis"]
	if s.flags.has("wall"):
		return ["Gegen den Fels geflogen", "mit %d m/s, abprallen geht bis 4 m/s" % int(s.impact_speed), " im Schacht"]
	return []


func result(s, view) -> Array:
	var out: Array = []
	if s.flags.has("module_down"):
		var m: Dictionary = view.camp.team.base.find(s.flags["module_down"])
		out.append([m.get("name", "Modul"), "kommt mit dem Rover" if m.get("state", "") == "unterwegs" else ("Punktlandung" if m.get("fine", false) else "steht auf dem Mond")])
	elif s.outcome == "moon" and s.find_payload("modul") != "" and Parts.part(s.find_payload("modul"))["place"] == "l":
		out.append([Parts.part(s.find_payload("modul"))["name"], "zu weit weg für den Rover, es wartet wieder in der Werkstatt"])
	if cargo.is_empty():
		return out
	var goods: String = view.camp.team.base.list_text(cargo)
	if s.outcome == "recovered":
		view.camp.bring_home(view.player, drop_cargo(s))
		out.append(["Waren vom Mond", goods])
	elif s.outcome == "moon":
		view.camp.return_goods(view.player, drop_cargo(s))
	else:
		out.append(["Waren verloren", goods])
	return out
