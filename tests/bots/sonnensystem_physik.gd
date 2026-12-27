extends "res://tests/bots/helfer.gd"
## Flug an Sonne, Mars und Asteroid. Die Schiffe werden dort hingesetzt, der Weg von der Erde ist ein eigenes Thema.
const Challenges = preload("res://scripts/challenges/index.gd")
const Bodies = preload("res://scripts/bodies.gd")
const ERDE := Bodies.ERDE
const MOND := Bodies.MOND
const MARS := Bodies.MARS
const ASTEROID := Bodies.ASTEROID
const SONNE := Bodies.SONNE

## Je ein Ziel um jeden neuen Körper, so wie es später in der Datei einer Herausforderung steht.
class Ziele extends "res://scripts/challenges/challenge.gd":
	const READY := true
	const GOALS := {
		"marsziel": {"name": "Marsziel", "r": 120000.0, "start": 0.7, "around": MARS},
		"steinziel": {"name": "Steinziel", "r": 4000.0, "start": -1.0, "around": ASTEROID},
		"sonnenziel": {"name": "Sonnenziel", "r": 5.0e7, "start": 2.0, "around": SONNE},
	}

	func wants(s, id: String) -> bool:
		return id in GOALS and not s.flags.has("dock_" + id)

	func arrive(s, id: String) -> bool:
		if id in GOALS: s.flags["dock_" + id] = true
		return id in GOALS

func t_sonnensystem_physik() -> void:
	unchanged()
	orbits(); edges(); arrive_at(MARS, 200000.0, 250.0); arrive_at(ASTEROID, 2500.0, 60.0); arrive_at(ASTEROID, 2500.0, 900.0)
	long_way(); leave_earth(); come_home(); surfaces(); goals()
	verdict("SONNENSYSTEM_PHYSIK")

func _ship(body: int, at: Array, epoch := 5000.0) -> Ship:
	var s := Ship.new(["kapsel", "tank_m", "tank_m", "funke"], {"computer": 3})
	s.epoch = epoch; s.grounded = false; s.ignited = true; s.throttle = 0.0; s.body = body
	s.x = at[0]; s.y = at[1]; s.vx = at[2]; s.vy = at[3]; return s

## Tempo auf einer Bahn mit diesem tiefsten und höchsten Punkt, am Winkel a, im Uhrzeigersinn. Das Schiff steht am tiefsten.
func _ellipse(body: int, low: float, high: float, a: float) -> Array:
	var v := sqrt(2.0 * Ship.MU[body] * high / (low * (low + high)))
	return [low * cos(a), low * sin(a), v * sin(a), -v * cos(a)]

## Ort und Tempo von der Sonne aus, ein Bereichswechsel darf daran nichts ändern.
func _absolute(s: Ship) -> Array:
	var m := Ship.body_offset(s.body, SONNE, s.now()); return [s.x + m[0], s.y + m[1], s.vx + m[2], s.vy + m[3]]

func _name(body: int) -> String: return Bodies.LIST[body]["name"]

## Erde und Mond rechnen wie vor der Sonne, auf die letzte Stelle genau.
func unchanged() -> void:
	for time in [0.0, 777.0, 1.7e6]:
		var m := Ship.moon_state(time)
		check(Ship.body_offset(MOND, ERDE, time) == m, "Der Mond steht von der Erde aus woanders")
		check(Ship.body_offset(ERDE, MOND, time) == [-m[0], -m[1], -m[2], -m[3]], "Die Erde steht vom Mond aus woanders")
		var s := _ship(MOND, [30000.0, 7000.0, 10.0, 180.0], time); var ex: float = 30000.0 + m[0]; var ey: float = 7000.0 + m[1]
		check(s.earth_altitude() == sqrt(ex * ex + ey * ey) - 100000.0, "Höhe über der Erde am Mond falsch")
	for b in [ERDE, MOND]: check(Ship.fine_step(b, 1.0e6, 0.0, 9000.0, 0.0, 0.0, 126.0) == 126.0, "%s: andere Schrittweite" % _name(b))
	check(Ship.orbit_roof(ERDE) == 1200000.0 - 193000.0 - 100000.0, "Andere Höchstbahn an der Erde")
	check(_ship(MOND, [27999.0, 0.0, 0.0, 0.0]).in_atmosphere() and not _ship(MOND, [28001.0, 0.0, 0.0, 0.0]).in_atmosphere(), "Bodennähe am Mond verschoben")

## Kreis und Ellipse um jeden neuen Körper, im Zeitraffer, den die Spieler halten. Nach mehreren Runden sind sie noch dieselben.
func orbits() -> void:
	for l in [[SONNE, 5.0e7, 5.0e7, 2], [SONNE, 2.0e7, 4.5e7, 2], [MARS, 90000.0, 90000.0, 20], [MARS, 80000.0, 1.0e6, 5], [ASTEROID, 2000.0, 2000.0, 20], [ASTEROID, 1800.0, 5000.0, 10]]:
		var body: int = l[0]; var s := _ship(body, _ellipse(body, l[1], l[2], 2.5)); var o := s.orbit(); var semi: float = (l[1] + l[2]) * 0.5
		var period := TAU * sqrt(semi * semi * semi / Ship.MU[body]); var low := INF; var high := 0.0; var n := 0
		check(s.can_warp(), "%s aus %d m: Zeitraffer geht nicht" % [_name(body), int(o[1])])
		s.hold_warp = true
		while s.t < period * l[3] and s.outcome == "" and s.body == body and n < 60 * 600: s.update(D); low = minf(low, s.radius()); high = maxf(high, s.radius()); n += 1
		var e := s.orbit()
		print("BAHN %s %d bis %d km, %d Runden in %d Bildern: tiefster %.3f, höchster Punkt %.3f km" % [_name(body), int(l[1] / 1000.0), int(l[2] / 1000.0), l[3], n, low / 1000.0, high / 1000.0])
		check(s.body == body and s.outcome == "" and s.t >= period * l[3], "%s: Bahn verloren nach %d s, %s" % [_name(body), int(s.t), s.outcome])
		check(absf(low - l[1]) < l[1] * 0.002 and absf(high - l[2]) < l[2] * 0.002, "%s: Bahn von %.0f bis %.0f m statt %.0f bis %.0f" % [_name(body), low, high, l[1], l[2]])
		check(absf(e[0] - o[0]) < l[2] * 0.002 and absf(e[1] - o[1]) < l[1] * 0.002, "%s: Bahnwerte wandern von %s nach %s" % [_name(body), o, e])

## Jede Grenze einmal hinaus und wieder hinein. Ort und Tempo im Ganzen bleiben, am Rand springt niemand hin und her.
func edges() -> void:
	for body in [ERDE, MARS, ASTEROID]:
		var soi := Bodies.soi(body)
		for out in [true, false]:
			var way := 1.0 if out else -1.0; var r: float = soi * (1.004 if out else 1.0001); var v := maxf(soi / 4000.0, 20.0) * way; var s := _ship(body, [r * 0.6, r * 0.8, v * 0.6, v * 0.8])
			if not out:
				var g := _absolute(s); s.body = SONNE; s.x = g[0]; s.y = g[1]; s.vx = g[2]; s.vy = g[3]
			var changes := 0; var n := 0
			while n < 400:
				var before := s.body; var was := _absolute(s); s._step(0.25); n += 1; var now := _absolute(s)
				if s.body == before: continue
				changes += 1
				check(Vector2(now[0] - was[0] - was[2] * 0.25, now[1] - was[1] - was[3] * 0.25).length() < 0.5, "%s: Sprung beim Wechsel" % _name(body))
				check(Vector2(now[2] - was[2], now[3] - was[3]).length() < 0.1, "%s: Tempo springt beim Wechsel" % _name(body))
			check(changes == 1 and s.body == (SONNE if out else body), "%s %s: %d Wechsel, zuletzt %s" % [_name(body), "hinaus" if out else "hinein", changes, _name(s.body)])

## Aus der Bahn um die Sonne an einem Körper vorbei. Vorspulen bis zu seinem Bereich, dann bis zum tiefsten Punkt: beides muss die Vorhersage treffen.
func arrive_at(body: int, pass_by: float, tempo: float) -> void:
	var soi := Bodies.soi(body); var m := Ship.body_state(body, 5000.0); var far := soi * 4.0
	var s := _ship(SONNE, [m[0] - far, m[1] + pass_by, m[2] + tempo, m[3]]); var word := "%s mit %d m/s" % [_name(body), int(tempo)]
	s.predict()
	check(s.next_event().size() > 0 and s.next_event()[0] == _name(body) + "bereich", "%s: nächstes Ereignis %s" % [word, s.next_event()])
	check(s.path_earth.is_empty() and s.path_moon.size() > 1 and s.path_next.size() > 1, "%s: Bahnen %d, %d, %d Punkte" % [word, s.path_earth.size(), s.path_moon.size(), s.path_next.size()])
	for p in s.path_next: check(p.length() < soi * 1.2, "%s: Ein Punkt der Bahn am Ziel liegt %.0f m weg" % [word, p.length()])
	var told := s.path_moon_pe; var start := s.event_list.duplicate()
	print("ANKUNFT %s: vorgespult zu %s, jetzt bei %s" % [word, skip(s), _name(s.body)])
	check(s.body == body, "%s: nach dem Vorspulen bei %s" % [word, _name(s.body)])
	s.predict(); var near := s.path_moon_pe; var best := INF
	check(s.event_list.any(func(e: Array) -> bool: return e[0] == "Periapsis"), "%s: kein tiefster Punkt in %s" % [word, s.event_list])
	s.coasting = true
	while s.body == body and s.outcome == "" and s.t < 1.0e6: s._step(clampf(soi / tempo / 2000.0, 0.01, 1.0)); best = minf(best, s.altitude())
	print("  tiefster Punkt %.0f m vorhergesagt, %.0f m am Rand, %.0f m geflogen" % [told, near, best])
	check(absf(told - best) < maxf(best, 100.0) * 0.1 and absf(near - best) < maxf(best, 100.0) * 0.05, "%s: vorhergesagt %.0f und %.0f m, geflogen %.0f m, %s" % [word, told, near, best, start])
	check(s.body == SONNE, "%s: fliegt nicht weiter um die Sonne" % word)

## Eine halbe Runde um die Sonne bis zum Asteroiden, dessen Bereich nur 13 km misst. Schon am Anfang stimmt die Vorhersage.
func long_way() -> void:
	var low := 5.0e7; var high := Bodies.dist(ASTEROID) + 3000.0; var semi := (low + high) * 0.5; var travel := PI * sqrt(semi * semi * semi / Ship.MU[SONNE])
	var m := Ship.body_state(ASTEROID, 5000.0 + travel); var s := _ship(SONNE, _ellipse(SONNE, low, high, atan2(m[1], m[0]) + PI))
	s.predict(); var told := s.path_moon_pe; var when := 0.0
	for e in s.event_list: if e[0] == "Asteroidbereich": when = e[1]
	check(when > 0.0, "Die Vorhersage findet den Asteroiden nicht: %s" % [s.event_list]); skip(s, "Asteroidbereich"); var best := INF; var at := s.t
	check(s.body == ASTEROID, "Nach dem Vorspulen nicht am Asteroiden, sondern bei %s" % _name(s.body)); s.coasting = true
	while s.body == ASTEROID and s.outcome == "": s._step(0.25); best = minf(best, s.altitude())
	print("HALBE RUNDE von %d s: Asteroid nach %d s vorhergesagt, dort nach %d s, tiefster Punkt %.0f m vorhergesagt, %.0f m geflogen" % [int(travel), int(when), int(at), told, best])
	check(absf(told - best) < 300.0, "Nach einer halben Runde %.0f m vorhergesagt, %.0f m geflogen" % [told, best])

## Zu schnell für die Erde: Das Schiff kreist danach um die Sonne, und die Höhe über der Erde wächst ohne Sprung weiter.
func leave_earth() -> void:
	var s := _ship(ERDE, [0.0, -3.0e6, 0.0, -300.0]); s.hold_warp = true; var before := 0.0; var n := 0
	while s.body == ERDE and n < 3000: before = s.earth_altitude(); s.update(D); n += 1
	check(s.body == SONNE and s.events.has("soi"), "Verlässt die Erde nicht, sondern ist bei %s" % _name(s.body))
	var step := s.earth_altitude() - before
	check(before > 3.6e6 and step > 0.0 and step < 1.0e5 and s.max_alt >= s.earth_altitude() - 1.0, "Höhe über der Erde springt beim Wechsel von %.0f um %.0f m" % [before, step])
	for i in 60: s.update(D)
	var o := s.orbit(); check(s.body == SONNE and o[1] > 5.0e7 and o[0] < 4.0e8, "Keine Bahn um die Sonne: %s" % [o])

## Von außen zurück in den Bereich der Erde, mit einer Vorhersage bis zur Luft.
func come_home() -> void:
	var m := Ship.body_state(ERDE, 5000.0); var s := _ship(SONNE, [m[0] + 4.2e6, m[1] + 380000.0, m[2] - 300.0, m[3]])
	s.predict(); check(s.next_event().size() > 0 and s.next_event()[0] == "Erdebereich", "Heimweg: nächstes Ereignis %s" % [s.next_event()])
	skip(s); check(s.at_home(), "Kommt nicht heim, sondern ist bei %s" % _name(s.body))
	s.predict(); check(s.path_earth.size() > 10 and s.event_list.any(func(e: Array) -> bool: return e[0] in ["Atmosphäre", "Periapsis"]), "Keine Vorhersage beim Heimkommen: %s" % [s.event_list])

## Die Sonne hat keinen Boden zum Landen. Am Mars gibt es dünne Luft.
func surfaces() -> void:
	var s := _ship(SONNE, [0.0, 4.001e6, 0.0, -300.0]); s.predict()
	check(not s.event_list.any(func(e: Array) -> bool: return e[0] == "Landeanflug"), "Landeanflug auf die Sonne")
	for i in 60 * 10: s.update(D)
	check(s.outcome == "crash" and s.burned, "In der Sonne endet der Flug mit '%s'" % s.outcome)
	s = _ship(MARS, [0.0, 60000.0, 0.0, -300.0]); var thin := s.air(); s.predict()
	check(thin > 0.0 and thin < 0.05 and s.in_atmosphere(), "Luft am Mars: %f" % thin)
	s = _ship(MARS, [0.0, 90000.0, 0.0, -300.0]); s.predict()
	check(s.event_list.any(func(e: Array) -> bool: return e[0] == "Atmosphäre") and s.path_impact, "Eintritt am Mars fehlt: %s" % [s.event_list])

## Startfenster, Vorhersage und Ankunft an einem Ziel um jeden neuen Körper.
func goals() -> void:
	Challenges.scripts["probeziele"] = Ziele; Challenges.with_goals(Ship.TARGETS)
	for l in [["marsziel", 80000.0], ["steinziel", 10500.0 / 5.0], ["sonnenziel", 3.0e7]]:
		var id: String = l[0]; var around := Ship.target_body(id); var s := _ship(around, _ellipse(around, l[1], l[1], 0.3)); s.target = id; s.targets.append(id)
		s.predict(); var w := s.window_time()
		check(s.at_target_body() and w > 0.0 and w < INF, "%s: kein Startfenster" % id)
		var at := Ship.target_state(id, s.now()); s.x = at[0] + 500.0; s.y = at[1]; s.vx = at[2]; s.vy = at[3] + 1.0
		s.predict(); var closest := s.closest_dist; s._step(D)
		check(closest < 600.0 and s.flags.has("dock_" + id), "%s: nicht angekommen, Annäherung %.0f m" % [id, closest])
	Challenges.scripts.erase("probeziele")
	for id in Ziele.GOALS: Ship.TARGETS.erase(id)
