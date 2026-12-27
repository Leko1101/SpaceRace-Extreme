extends "res://scripts/challenges/challenge.gd"
## Die Landung auf dem Mars. Seine Luft ist zu dünn für den Fallschirm allein und dick genug zum Verglühen.
##
## Der Weg: Am Anflug muss der tiefste Punkt der Bahn im Korridor liegen. Zu hoch, und die Luft hält das Schiff nicht, zu tief, und es
## verglüht oder schlägt irgendwo auf. Im Korridor bremst die Luft es in eine Umlaufbahn. Von dort geht es zur Stadt: gegen die
## Flugrichtung bremsen, fallen, mit dem Triebwerk unter das Tempo für den Schirm, am Schirm sinken, mit dem Triebwerk aufsetzen.
## Der Rechner sagt nur an. Alles steuern die Spieler.
##
## Die Vorhersage fliegt den Rest des Weges mit fly() voraus, viermal je Sekunde. off ist überall der Weg in Metern rechts vom Landeplatz.

const Mars = preload("res://scripts/projects/mars.gd")
const Bodies = preload("res://scripts/bodies.gd")
const Parts = preload("res://scripts/parts.gd")

const READY := true
const MARS := Bodies.MARS
const TERRAIN := 2500.0             # so weit um den Landeplatz ist der Boden nicht glatt
const DRAG := 1.6                   # Luftwiderstand mit dem Triebwerk nach vorn, wie in ship.gd. So rechnet die Vorhersage, so müssen sie fliegen
const HOT := 0.9                    # mehr Hitze lässt der Korridor nicht zu
const HIGHEST := 9000.0             # höher sucht der Korridor nicht, dort bremst die Luft kaum noch
const PARTS := 31                   # in so vielen Schritten wird er abgesucht
const DIVES := [-3000.0, 0.0, 2000.0, 3500.0, 5000.0]   # so hoch zielt die Bahn beim Abstieg zur Stadt: die steilste, bei der das Triebwerk noch rechtzeitig bremst
const SLOWED := 1500.0              # so hoch über dem Boden muss es dann langsam genug für den Schirm sein, sonst war der Abstieg zu steil
const BRAKE_AT := 7000.0            # in dieser Höhe soll das Bremsen mit dem Triebwerk beginnen
const CHUTE_BELOW := 8000.0         # wie in ship.gd: Darüber öffnet der Schirm nicht
const STEADY := 15000.0             # so hoch liegt der tiefste Punkt einer sicheren Umlaufbahn mindestens
const CLIMB := 25000.0              # so hoch soll die Bahn beim Start von der Stadt reichen, bevor der Schub ausgeht
const LEAN_BY := 9000.0             # bis zu dieser Höhe hat sich die Rakete dabei ganz zur Seite geneigt. An der Erde dauert es länger
const LEAN := 85.0                  # so weit, in Grad
const ROOF := 1.9e6                 # so hoch darf sie höchstens reichen, sonst verliert der Mars das Schiff bei der kleinsten Störung

var city := Callable()              # fragt die Stadt: city() -> {"open", "boxes", "tank"}
var way := {}                       # so geht es ohne Schub weiter, siehe fly(), {} weit weg vom Mars
var stop := {}                      # so geht es weiter, wenn das Triebwerk ab jetzt bis zum Schirm bremst
var corridor: Array = []            # [unten, oben]: Hier darf der tiefste Punkt liegen, in Metern. [] wird noch gerechnet, [0, 0] = es gibt keinen
var burn: Array = []                # nächster Abstieg zur Stadt: [Sekunden, m/s] oder []
var falling := false                # der Abstieg zur Stadt läuft: angesagt gebremst, seitdem führt die Bahn in die Luft
var _order: Array = []              # so stark war dafür zuletzt zu bremsen, bei so viel Δv im Tank: [m/s, Δv]
var _dive: Array = []               # das letzte Ergebnis von _aim() und wofür es gilt: [Bahn und Masse, Ergebnis]
var climbed := false                # beim Start von der Stadt reicht die Bahn schon hoch genug
var uneven := false                 # die Bahn um den Mars ist zu schief für ein Startfenster
var _scan: Array = []               # schon abgesuchte Höhen: [Höhe, Ausgang]
var _for := Vector2.ZERO            # dafür gilt der Korridor: Energie der Bahn und Masse


func begin(s, view) -> void:
	var project: Mars = view.camp.team.projects["mars"]
	if project.modules.is_empty():
		return
	city = project.info
	s.targets.append("mars")


# --- Boden --------------------------------------------------------------------------------

## Meter rechts vom Landeplatz, INF wenn es hier keinen gibt.
func gap(s) -> float:
	return Mars.pad_gap(s.x, s.y) if s.body == MARS and city.is_valid() else INF


func ground(s) -> float:
	var d := gap(s)
	return Mars.height(d) if absf(d) < TERRAIN else 0.0


func slope(s) -> float:
	var d := gap(s)
	return Mars.slope(d) if absf(d) < TERRAIN else 0.0


# --- Vorausfliegen ------------------------------------------------------------------------

## Fliegt von einem Punkt aus weiter, bis das Schiff aufkommt oder die Luft wieder verlässt. brake_at: Ab dieser Höhe bremst das
## Triebwerk voll, bis der Schirm aufgehen kann, ohne Schirm bis fast zum Stillstand. -INF = nie.
## {"end": "boden" | "bahn" (danach eine Umlaufbahn) | "weg" (die Luft hält es nicht), "off", "speed" am Ende, "heat" = Spitze, "slow_at" = Höhe, in der brake_at fertig war,
## "high" = höchster Punkt danach, "swept" = Winkel bis dorthin}
func fly(s, px: float, py: float, ux: float, uy: float, hot: float, brake_at := -INF) -> Dictionary:
	var mu := Bodies.mu(MARS)
	var ground_r := Bodies.radius(MARS)
	var roof := ground_r + Bodies.atmo(MARS)
	var top: Dictionary = s.segs[0]
	var seg: Dictionary = s.bottom()
	var out: Array = Parts.engine_output(seg, s.levels, 0.0)
	var mass := Parts.total_mass(s.segs)
	var fuel := Parts.seg_fuel(seg)
	var shield: bool = s.has_shield()
	var slow: float = top["chute_speed"] * 0.95 if top["chute"] else 25.0
	var open: float = s.chute_open
	var pull := 0.0
	var peak := hot
	var from := atan2(py, px)
	var turn := signf(px * uy - py * ux)
	var done := false
	var slow_at := 0.0
	for i in 4000:
		var r := sqrt(px * px + py * py)
		var alt := r - ground_r
		var v := sqrt(ux * ux + uy * uy)
		var falling := px * ux + py * uy < 0.0
		if alt <= 0.0 or r > roof + 1.0 and not falling:
			break
		var dt := 0.1 if alt < 1500.0 or brake_at > -INF and alt < CHUTE_BELOW else 0.4
		var g := -mu / (r * r * r)
		ux += g * px * dt
		uy += g * py * dt
		if alt < brake_at and not done and fuel > 0.0:
			done = v < slow and (alt < CHUTE_BELOW or not top["chute"])
			if done:
				slow_at = alt
			var a := minf(out[0] / mass * dt, v) / maxf(v, 0.01)
			ux -= ux * a
			uy -= uy * a
			fuel -= out[1] * dt
			mass -= out[1] * dt
		v = sqrt(ux * ux + uy * uy)
		var thick: float = s.density(MARS, alt)
		if top["chute"] and falling and alt < CHUTE_BELOW and v < top["chute_speed"] and pull < s._chute_limit(v, alt):
			open = minf(1.0, open + dt / 3.0)
		var cda: float = DRAG + 0.15 * seg["sides"] + 400.0 * top["chute_size"] * open * open
		hot = (hot + s.heating(v, thick, shield, not falling, MARS) * dt) * exp(-s.HEAT_COOL * dt)
		peak = maxf(peak, hot)
		var f := 1.0 / (1.0 + 0.6 * thick * cda / (mass * 1000.0) * v * dt)
		pull = v * (1.0 - f) / dt / 9.81
		ux *= f
		uy *= f
		px += ux * dt
		py += uy * dt
	var end_r := sqrt(px * px + py * py)
	var end_v := sqrt(ux * ux + uy * uy)
	var energy := end_v * end_v * 0.5 - mu / end_r
	var high := INF
	if energy < 0.0:
		var spin := px * uy - py * ux
		high = -mu / (2.0 * energy) * (1.0 + sqrt(maxf(0.0, 1.0 + 2.0 * energy * spin * spin / (mu * mu)))) - ground_r
	var end := "boden"
	if end_r > ground_r + 500.0:
		end = "bahn" if high < ROOF else "weg"
	return {"end": end, "off": Mars.pad_gap(px, py), "speed": end_v, "slow_at": slow_at, "heat": peak, "high": high, "swept": fposmod((atan2(py, px) - from) * turn, TAU)}


## Dieselbe Reise vom Rand der Luft aus, mit einer Bahn dieser Energie und diesem tiefsten Punkt. [] = So eine Bahn gibt es nicht.
func enter(s, energy: float, low: float, brake_at := -INF) -> Dictionary:
	var mu := Bodies.mu(MARS)
	var r := Bodies.radius(MARS) + Bodies.atmo(MARS)
	var v := sqrt(maxf(0.0, 2.0 * (energy + mu / r)))
	var rp := Bodies.radius(MARS) + low
	var side := rp * sqrt(maxf(0.0, 2.0 * (energy + mu / rp))) / r
	if side > v:
		return {}
	return fly(s, r, 0.0, -sqrt(v * v - side * side), -side, 0.0, brake_at)


static func energy_of(s) -> float:
	return s.speed() * s.speed() * 0.5 - Bodies.mu(MARS) / s.radius()


## Läuft vor jeder Vorhersage des Schiffs und rechnet alles neu, was die Anzeige braucht.
func forecast(s, b: int, _px: float, _py: float) -> void:
	if b >= 0:
		return
	way = {}
	stop = {}
	burn = []
	if s.body != MARS or s.grounded or s.outcome != "":
		falling = false
		_order = []
		_scan = []
		corridor = []
		return
	var low: float = s.orbit()[1]
	var air := Bodies.atmo(MARS)
	_search(s)
	if low >= air:
		falling = false
	elif not _order.is_empty():
		falling = true
	if s.altitude() < air:
		way = fly(s, s.x, s.y, s.vx, s.vy, s.heat)
		if (way["end"] == "boden" or falling) and s.chute_open < 0.5:
			stop = fly(s, s.x, s.y, s.vx, s.vy, s.heat, INF)
	elif low < air and (s.vertical_speed() < 0.0 or s.orbit()[0] < Bodies.soi(MARS)):
		way = enter(s, energy_of(s), low)
		if not way.is_empty() and way["end"] == "boden":
			way["off"] = _offset(way["swept"] + _coast(s, Bodies.radius(MARS) + air), s)
	if city.is_valid() and low >= air and s.orbit()[0] < ROOF and not s.flags.has("at_mars"):
		burn = _descent(s)
		_order = [burn[1], s.delta_v()] if not burn.is_empty() and burn[0] < 20.0 else []


## Sucht den Korridor ab, je Vorhersage zwei Höhen, damit das Bild nicht ruckelt. Ändern sich Tempo oder Masse deutlich, von vorn.
func _search(s) -> void:
	var now := Vector2(energy_of(s) / 1000.0, Parts.total_mass(s.segs))
	if s.altitude() < Bodies.atmo(MARS):
		return
	if absf(now.x - _for.x) > 3.0 or absf(now.y - _for.y) > 0.05 * _for.y:
		_for = now
		_scan = []
	if _scan.size() >= PARTS:
		return
	for i in 2:
		if _scan.size() < PARTS:
			var low := HIGHEST * _scan.size() / (PARTS - 1.0)
			_scan.append([low, enter(s, energy_of(s), low)])
	if _scan.size() < PARTS:
		return
	var good := _scan.filter(func(e: Array) -> bool: return not e[1].is_empty() and e[1]["end"] == "bahn" and e[1]["heat"] < HOT)
	corridor = [good[0][0], good[-1][0]] if not good.is_empty() else [0.0, 0.0]


# --- Abstieg aus der Umlaufbahn --------------------------------------------------------------

## Winkel, den das Schiff ohne Schub noch bis zum Abstand r_in auf dem Weg nach unten zurücklegt.
static func _coast(s, r_in: float) -> float:
	return _sweep(s.radius(), s.vertical_speed(), absf(s.x * s.vy - s.y * s.vx), energy_of(s), r_in)


static func _sweep(r: float, climb: float, spin: float, energy: float, r_in: float) -> float:
	var mu := Bodies.mu(MARS)
	var p := spin * spin / mu
	var e := sqrt(maxf(1e-9, 1.0 + 2.0 * energy * spin * spin / (mu * mu)))
	var here := acos(clampf((p / r - 1.0) / e, -1.0, 1.0)) * (1.0 if climb >= 0.0 else -1.0)
	var there := -acos(clampf((p / r_in - 1.0) / e, -1.0, 1.0))
	return fposmod(there - here, TAU)


## Meter rechts vom Landeplatz, wenn das Schiff von hier aus noch diesen Winkel zurücklegt.
func _offset(swept: float, s) -> float:
	return wrapf(Mars.ANGLE - s.up_angle() - swept * signf(s.x * s.vy - s.y * s.vx), -PI, PI) * Bodies.radius(MARS)


## Wann und wie stark gegen die Flugrichtung bremsen, damit es in BRAKE_AT Metern Höhe mit dem Triebwerk weitergeht und das Schiff am
## Schirm über dem Landeplatz hängt: [Sekunden, m/s], [] ohne sichere Umlaufbahn.
func _descent(s) -> Array:
	var mu := Bodies.mu(MARS)
	var planet := Bodies.radius(MARS)
	var o: Array = s.orbit()
	var high: float = planet + o[0]
	var low: float = planet + o[1]
	var semi := (high + low) * 0.5
	var ecc := maxf((high - low) / (high + low), 1e-6)
	var flat := semi * (1.0 - ecc * ecc)
	var spin := sqrt(mu * flat)
	var energy := -mu / (2.0 * semi)
	var turn := signf(s.x * s.vy - s.y * s.vx)
	var here := acos(clampf((flat / s.radius() - 1.0) / ecc, -1.0, 1.0)) * (1.0 if s.vertical_speed() >= 0.0 else -1.0)
	var aim := _aim(s, high, low)
	if aim.is_empty():
		return []
	var dive: float = aim[0]
	var probes: Array = aim[1]
	var goal: float = (Mars.ANGLE - s.up_angle()) * turn
	var before := 0.0
	for i in 97:
		var at := here + TAU * i / 96.0
		var r := flat / (1.0 + ecc * cos(at))
		var v := sqrt(2.0 * (energy + mu / r))
		var rp := planet + dive
		var keep := sqrt((mu / rp - mu / r) / maxf(spin * spin / (2.0 * rp * rp) - v * v * 0.5, 1e-6))
		var air: float = lerpf(probes[1], probes[0], (r - low) / maxf(high - low, 1.0)) if high - low > 1.0 else probes[0]
		var climb := mu / spin * ecc * sin(at) * keep
		var swept := _sweep(r, climb, spin * keep, keep * keep * v * v * 0.5 - mu / r, planet + Bodies.atmo(MARS))
		var miss := wrapf(at - here + swept + air - goal, -PI, PI)
		if i > 0 and before < 0.0 and miss >= 0.0 and miss - before < 1.0:
			var part := -before / (miss - before)
			var spot := at - TAU / 96.0 * (1.0 - part)
			var dv := v * (1.0 - keep)
			return [maxf(0.0, _clock(spot, ecc, semi) - _clock(here, ecc, semi) - dv / maxf(s._full_accel(), 0.5) * 0.5), dv]
		before = miss
	return []


## Wie hoch der Abstieg aus dieser Bahn zielen soll und wie weit das Schiff danach in der Luft kommt: [Höhe, [Winkel von ganz oben,
## Winkel von ganz unten]]. Dazwischen liegt die Strecke fast genau dazwischen. Schwere Schiffe aus hohen Bahnen kommen steil herein und
## bremsen langsam: Für sie muss der Abstieg flacher sein. [] = es gibt keinen.
func _aim(s, high: float, low: float) -> Array:
	var what := [roundi(high / 2000.0), roundi(low / 500.0), roundi(Parts.total_mass(s.segs) * 20.0)]
	if not _dive.is_empty() and _dive[0] == what:
		return _dive[1]
	var planet := Bodies.radius(MARS)
	var out: Array = []
	for aim: float in DIVES:
		var trips := [high, low].map(func(r: float) -> Dictionary: return enter(s, -Bodies.mu(MARS) / (r + planet + aim), aim, BRAKE_AT))
		if trips.any(func(trip: Dictionary) -> bool: return trip.get("end", "") != "boden"):
			break
		out = [aim, [trips[0]["swept"], trips[1]["swept"]]]
		if trips.all(func(trip: Dictionary) -> bool: return trip["slow_at"] >= SLOWED):
			break
	_dive = [what, out]
	return out


## Sekunden seit dem tiefsten Punkt einer Ellipse bis zum Winkel at, läuft über volle Runden weiter.
static func _clock(at: float, ecc: float, semi: float) -> float:
	var rounds := floorf((at + PI) / TAU)
	var f := at - rounds * TAU
	var mid := 2.0 * atan2(sqrt(1.0 - ecc) * sin(f * 0.5), sqrt(1.0 + ecc) * cos(f * 0.5))
	return (mid - ecc * sin(mid) + rounds * TAU) * sqrt(semi * semi * semi / Bodies.mu(MARS))


func marks(s) -> Array:
	return [["Bremspunkt Marsstadt", s.t + burn[0] - 4.0]] if s.has_computer() and not burn.is_empty() else []


# --- Ansagen ----------------------------------------------------------------------------------

## Sekunden, bis das Triebwerk bremsen muss, damit das Schiff am Landeplatz ankommt. INF ohne Vorhersage.
func brake_in(s) -> float:
	if stop.is_empty() or not city.is_valid():
		return INF
	var right := -signf(s.x * s.vy - s.y * s.vx)
	var side: float = absf(s.x * s.vy - s.y * s.vx) / s.radius()
	return -stop["off"] * right / maxf(side, 1.0)


func plan(s) -> Array:
	if s.body != MARS:
		return []
	if s.flags.has("at_mars"):
		return _plan_home(s)
	if s.target != "mars":
		return []
	if s.altitude() < Bodies.atmo(MARS):
		return _plan_air(s)
	var low: float = s.orbit()[1]
	var high: float = s.orbit()[0]
	if high < ROOF and low >= Bodies.atmo(MARS):
		if burn.is_empty():
			return []
		if burn[0] < 3.0:
			return ["JETZT %d m/s gegen die Flugrichtung bremsen" % int(burn[1]), "Lage Retrograd. Danach fällt ihr auf die Stadt zu.", true]
		return ["Abstieg zur Marsstadt in %d:%02d" % [int(burn[0]) / 60, int(burn[0]) % 60], "Dann %d m/s gegen die Flugrichtung bremsen." % int(burn[1]), false]
	if falling and _order[0] - _order[1] + s.delta_v() > 1.0:
		return ["JETZT %d m/s gegen die Flugrichtung bremsen" % int(_order[0] - _order[1] + s.delta_v()), "Lage Retrograd. Danach fällt ihr auf die Stadt zu.", true]
	if falling or way.get("end", "") == "boden" and absf(way["off"]) < 30000.0:
		return ["Kurs auf die Marsstadt", "Unter 10 km beginnt die Luft. Dann sagt der Rechner das Bremsen an.", false]
	if high < ROOF:
		return _plan_raise(s, high)
	if s.vertical_speed() > 0.0:
		return []
	return _plan_approach(s, low)


## Von weit draußen: Liegt der tiefste Punkt im Korridor?
func _plan_approach(_s, low: float) -> Array:
	if corridor.is_empty():
		return ["Anflug auf den Mars", "Der Rechner sucht den Korridor ...", false]
	if corridor[1] <= 0.0:
		return ["Zu schnell für die Luft des Mars", "Vor dem Eintritt gegen die Flugrichtung bremsen, oder mit Hitzeschild kommen.", true]
	var where := "Tiefster Punkt in den Korridor: %.1f bis %.1f km. Schub quer zur Flugrichtung." % [corridor[0] / 1000.0, corridor[1] / 1000.0]
	if low > corridor[1]:
		return ["Zu flach: Die Luft hält euch nicht", where, false]
	if low < corridor[0]:
		return ["Zu steil: %s" % ("Ihr verglüht" if way.get("heat", 0.0) >= HOT else "Ihr schlagt auf"), where, true]
	return ["Im Korridor", "Lage Retrograd, bis ihr wieder aus der Luft seid. Dann bremst sie genau richtig.", false]


## Fliegt das Triebwerk voran? Nur so bremst die Luft wie vorhergesagt.
func _tail_first(s) -> bool:
	return absf(angle_difference(s.ang, atan2(-s.vy, -s.vx))) < 0.5


## Nach dem Bremsen in der Luft führt die Bahn wieder hinein: am höchsten Punkt anheben.
func _plan_raise(s, high: float) -> Array:
	var dv := _raise_dv(s, high)
	# Ein langer Schub hebt den höchsten Punkt mit an, deshalb gilt er beim Brennen länger als nah
	var near: bool = s.radius() > (Bodies.radius(MARS) + high) * (0.95 if s.thrust_now > 0.0 else 0.985)
	# Beim Start von der Stadt ist der höchste Punkt vorbei: Ein zweites Mal kommt er erst hinter dem Boden
	if s.flags.has("at_mars") and s.vertical_speed() < 0.0 and s.orbit()[1] < Bodies.atmo(MARS):
		near = true
	return ["JETZT %d m/s in Flugrichtung" % int(dv) if near else "Am höchsten Punkt %d m/s in Flugrichtung" % int(dv), "Lage Prograd. Sonst fallt ihr wieder in die Luft.", near]


## Von der Stadt nach Hause: erst in eine sichere Umlaufbahn, ab da sagt der Transferrechner das Startfenster zur Erde an.
func _plan_home(s) -> Array:
	var high: float = s.orbit()[0]
	var low: float = s.orbit()[1]
	# Einmal hoch genug, darf die Luft wieder etwas davon nehmen, sonst springt die Ansage hin und her
	climbed = high >= (CLIMB - 3000.0 if climbed else CLIMB)
	if high < ROOF and climbed:
		if s.thrust_now > 0.0 and s.vertical_speed() > 0.0 and low < 0.0 and s.altitude() < high * 0.7:
			return ["Hoch genug: Schub aus", "Am höchsten Punkt geht es weiter.", true]
		var up := _plan_raise(s, high)
		# Wer schon dabei ist, macht die Bahn gleich rund. Von dort trifft das Startfenster am genauesten
		if low < STEADY or up[2] and s.thrust_now > 0.0 and _raise_dv(s, high) > 5.0:
			return up
	if low >= STEADY and high < ROOF and _lopsided(s):
		return _plan_round(s, high)
	if low >= STEADY or high >= ROOF:
		return ["Heim zur Erde", "Stellt das Ziel auf Erde, dann sagt der Rechner das Startfenster an.", false] if s.target == "mars" else []
	if s.vertical_speed() < 0.0 and s.thrust_now <= 0.0:
		return _plan_air(s) if s.in_atmosphere() else _plan_raise(s, high)
	var info := "Vollgas, bis die Bahn %d km hoch reicht. Jetzt sind es %d km." % [int(CLIMB / 1000.0), int(high / 1000.0)]
	# Rückwärts herum gibt es kein Startfenster: Alle Körper kreisen im Uhrzeigersinn
	if s.x * s.vy - s.y * s.vx > 40.0 * s.radius():
		return ["Falsche Seite: nach rechts neigen", "Nur rechtsherum gibt es ein Startfenster zur Erde.", true]
	var lean := roundi(lean_at(s.altitude()) / 5.0) * 5
	return ["Senkrecht aufsteigen" if lean == 0 else "%d° nach rechts neigen" % lean, info, false]


## Ist die Bahn so schief, dass der Transferrechner kein Startfenster nennt (Grenze 0,15 in _far_window)? Wer schon dabei ist, macht sie fast ganz rund.
func _lopsided(s) -> bool:
	uneven = s.orbit()[2] > (0.06 if uneven and s.thrust_now > 0.0 else 0.14)
	return uneven


## Sicher, aber schief: am höchsten Punkt so viel Schub, bis der tiefste genauso hoch liegt.
func _plan_round(s, high: float) -> Array:
	var top := Bodies.radius(MARS) + high
	var dv := maxf(1.0, sqrt(Bodies.mu(MARS) / top) - absf(s.x * s.vy - s.y * s.vx) / top)
	var near: bool = s.radius() > top * (0.95 if s.thrust_now > 0.0 else 0.985)
	return ["JETZT %d m/s in Flugrichtung" % int(dv) if near else "Am höchsten Punkt %d m/s in Flugrichtung" % int(dv), "Nur aus einer runden Bahn gibt es ein Startfenster.", near]


## So weit soll sich die Rakete beim Start von der Stadt in dieser Höhe nach rechts neigen, in Grad.
static func lean_at(high: float) -> float:
	return LEAN * smoothstep(0.0, LEAN_BY, high)


## So viel Schub in Flugrichtung fehlt am höchsten Punkt noch bis zu einer sicheren Umlaufbahn.
func _raise_dv(s, high: float) -> float:
	var mu := Bodies.mu(MARS)
	var top := Bodies.radius(MARS) + high
	var goal := Bodies.radius(MARS) + maxf(STEADY, minf(high, STEADY * 2.0))
	return sqrt(2.0 * mu * goal / (top * (top + goal))) - absf(s.x * s.vy - s.y * s.vx) / top


func _plan_air(s) -> Array:
	if way.is_empty():
		return []
	if s.chute_open <= 0.0 and not _tail_first(s):
		return ["Dreht das Triebwerk nach vorn", "Lage Retrograd, sonst bremst die Luft zu wenig.", true]
	if way["end"] == "weg" and not falling:
		return ["Zu flach: Die Luft hält euch nicht", "JETZT gegen die Flugrichtung bremsen.", true]
	if way["end"] == "bahn" and not falling:
		return ["Die Luft bremst euch", "Lage Retrograd. Danach steigt ihr noch einmal bis %d km." % int(way["high"] / 1000.0), false]
	if s.chute_open > 0.0:
		return ["Am Schirm", "Kurz über dem Boden mit dem Triebwerk unter 10 m/s bremsen.", false]
	if stop.is_empty() or not city.is_valid():
		return []
	if s.speed() < s.segs[0]["chute_speed"] and s.segs[0]["chute"]:
		return ["Langsam genug für den Fallschirm", "Er öffnet sich von selbst." if s.chute_armed else "Schaltet ihn mit der Taste für die Stufe scharf.", not s.chute_armed]
	var wait := brake_in(s)
	var warn := "Lage Retrograd, bis der Fallschirm aufgeht." if s.segs[0]["chute"] else "Lage Retrograd, ohne Schirm bis zum Boden."
	# Auch wer zu kurz hereinkommt, soll noch hoch genug langsam genug für den Schirm sein
	var late: bool = stop["speed"] > 60.0 or s.segs[0]["chute"] and stop["slow_at"] < SLOWED
	if stop["end"] == "boden" and late or wait <= 0.5:
		return ["JETZT VOLLGAS gegen die Flugrichtung", warn, true]
	return ["Bremsen in %d s" % int(wait), warn, wait < 5.0]


# --- Am Boden -----------------------------------------------------------------------------------

## Neben der Stadt geht der Flug weiter: ausladen, tanken, den Schirm neu packen, wieder starten. Anderswo endet er.
func landed(s) -> bool:
	var d := gap(s)
	if d == INF or Mars.rating(d) == 0:
		return false
	s.flags["at_mars"] = true
	if not "erde" in s.targets:
		s.targets.append("erde")
	climbed = false
	s.target = "erde"               # von hier geht es nach Hause
	s.chute_open = 0.0
	s.chute_armed = false
	s.sas = 0                       # mit „Retrograd“ kippte das Schiff beim nächsten Start um
	var uid: String = s.find_payload("modul")
	if uid != "" and Parts.part(uid)["place"] == "r":
		s.remove_payload("modul")
		s.flags["mars_down"] = uid
		s.flags["mars_off"] = d
		s.events.append("mars_down")
	refuel(s)
	s.events.append("mars_city")
	return true


## Steht das Schiff so nah an der offenen Stadt, dass sie es betanken kann?
func at_city(s) -> bool:
	return s.grounded and s.flags.has("at_mars") and city.is_valid() and city.call()["open"] and Mars.rating(gap(s)) >= 2


## Die Stadt füllt die laufende Stufe so weit auf, wie Landestation und Fusionswerke reichen.
func refuel(s) -> void:
	var seg: Dictionary = s.bottom()
	if not at_city(s) or seg["engines"].is_empty():
		return
	var part: float = clampf(city.call()["tank"] / 100.0, 0.0, 1.0)
	if seg["fuel"] < seg["fuel_max"] * part:
		seg["fuel"] = seg["fuel_max"] * part
		seg["gas"] = seg["gas_max"]
		s.events.append("mars_fuel")


## Auf die eigene Stadt gestürzt? Auch der Weg innerhalb eines Schrittes zählt.
func check(s, dt: float) -> void:
	var d := gap(s)
	if absf(d) > 150.0 or s.altitude() > 60.0:
		return
	var up := Vector2(s.x, s.y).normalized()
	var side: float = s.vx * up.y - s.vy * up.x
	var n := maxi(1, ceili(s.speed() * dt / (Mars.CELL * 0.5)))
	for i in n:
		var back := dt * i / n
		for b in city.call()["boxes"]:
			if absf(d - side * back - b.x) < Mars.CELL * 0.5 and s.altitude() - s.vertical_speed() * back < b.y + Mars.CELL * 0.5:
				s.impact_speed = s.speed()
				s.flags["hit_city"] = true
				s.outcome = "crash"
				return


func loss(s) -> Array:
	return ["Auf die Stadt gestürzt", "der Landeplatz liegt rechts daneben", " auf eurer Marsstadt"] if s.flags.has("hit_city") else []


func result(s, view) -> Array:
	var project: Mars = view.camp.team.projects["mars"]
	if s.flags.has("mars_down"):
		var m: Dictionary = project.find(s.flags["mars_down"])
		return [[m.get("name", "Modul"), "kommt mit dem Rover" if m.get("state", "") == "unterwegs" else ("Punktlandung" if m.get("fine", false) else "steht auf dem Mars")]]
	var uid: String = s.find_payload("modul")
	if s.outcome == "moon" and s.body == MARS and uid != "" and Parts.part(uid)["place"] == "r":
		return [[Parts.part(uid)["name"], "zu weit weg für den Rover, es wartet wieder in der Werkstatt"]]
	return []
