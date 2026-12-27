extends RefCounted
## Wege zwischen Himmelskörpern: wann und wie schnell ein Schiff seine Umlaufbahn verlassen muss, um zu einem anderen Körper zu
## kommen, der wie seiner um die Sonne kreist. Reine Rechnung, ship.gd macht daraus das Startfenster. Alle Bahnen laufen im Uhrzeigersinn.

const Bodies = preload("res://scripts/bodies.gd")

const EDGE := 1.00499               # so weit über dem Rand wechselt der Bereich wirklich, siehe body_at() in ship.gd


## Ort und Tempo eines Körpers um den, um den er kreist: [Ort, Tempo] als Vector2 reicht hier, es geht nur um eine Ansage.
static func _at(b: int, time: float) -> Array:
	var d: Dictionary = Bodies.LIST[b]
	var a: float = d["start"] + d["omega"] * time
	var out := Vector2.from_angle(a) * float(d["dist"])
	return [out, Vector2(-out.y, out.x) * float(d["omega"])]


## Der Weg aus der Bahn um b hinaus, wenn das Schiff zur Zeit leave den Rand des Bereichs erreicht. low = Abstand beim Zünden.
## goal: Körper am Ziel, oder die Sonne. Dann ist far der tiefste Punkt der Bahn, die nach zwei Runden wieder zur Erde führt.
## {"angle": hier wird gezündet, "speed": so schnell danach, "energy", "climb": Sekunden bis zum Rand, "away": Winkel dort von der
## Sonne aus, "travel": Sekunden vom Rand bis zum Ziel}
static func way_out(b: int, goal: int, far: float, low: float, leave: float) -> Dictionary:
	var mu := Bodies.mu(b)
	var parent: int = Bodies.LIST[b]["parent"]
	var sun := Bodies.mu(parent)
	var edge := Bodies.soi(b) * EDGE
	var here := _at(b, leave)
	var home: float = Bodies.dist(b)
	var p := Vector2.ZERO
	var out := {}
	for i in 12:
		var at: Vector2 = here[0] + p
		var r := at.length()
		var semi := (home + far) * 0.5 if goal == parent else (r + far) * 0.5
		var want := Vector2(at.y, -at.x) / r * sqrt(sun * (2.0 / r - 1.0 / semi))
		var rel: Vector2 = want - here[1]
		var energy := rel.length_squared() * 0.5 - mu / edge
		if absf(energy) < 1.0:
			energy = 1.0
		var fast := sqrt(2.0 * (energy + mu / low))
		var turn := low * fast                          # Drehimpuls
		var side := minf(turn / edge, rel.length())
		var rise := sqrt(maxf(rel.length_squared() - side * side, 0.0))
		var spot := rel.angle() + atan2(side, rise)
		var ecc := low * fast * fast / mu - 1.0
		var past := acos(clampf((turn * turn / (mu * edge) - 1.0) / ecc, -1.0, 1.0))
		p = Vector2.from_angle(spot) * edge
		out = {"angle": wrapf(spot + past, -PI, PI), "speed": fast, "energy": energy, "climb": _climb(mu, energy, ecc, edge),
			"away": (here[0] + p).angle(), "travel": PI * sqrt(semi * semi * semi / sun)}
	return out


## Sekunden vom tiefsten Punkt einer Bahn bis zum Abstand edge.
static func _climb(mu: float, energy: float, ecc: float, edge: float) -> float:
	var semi := absf(mu / (2.0 * energy))
	var beat := sqrt(semi * semi * semi / mu)
	if energy < 0.0:
		var a := acos(clampf((1.0 - edge / semi) / ecc, -1.0, 1.0))
		return beat * (a - ecc * sin(a))
	var c := maxf((1.0 + edge / semi) / ecc, 1.0)
	var h := log(c + sqrt(c * c - 1.0))
	return beat * (ecc * sinh(h) - h)


## Das nächste Fenster nach way_out(), frühestens zur Zeit first am Rand. Um "late" Sekunden darf es schon vorbei sein.
## Zurück kommt dasselbe wie bei way_out() mit "leave", der Zeit am Rand.
static func window(b: int, goal: int, far: float, low: float, first: float, late: float) -> Dictionary:
	var parent: int = Bodies.LIST[b]["parent"]
	var out := way_out(b, goal, far, low, first)
	if goal == parent:
		return out.merged({"leave": first}, true)
	var rate: float = Bodies.LIST[goal]["omega"] - Bodies.LIST[b]["omega"]
	var at := first - late
	for i in 8:
		var trip := way_out(b, goal, far, low, at)
		# So weit steht das Ziel bei der Ankunft neben dem Punkt gegenüber der Abreise
		var miss: float = _at(goal, at + trip["travel"])[0].angle() - (trip["away"] - PI)
		at += fposmod(-miss * signf(rate), TAU) / absf(rate) if i == 0 else -wrapf(miss, -PI, PI) / rate
	out = way_out(b, goal, far, low, at)
	return out.merged({"leave": at}, true)
