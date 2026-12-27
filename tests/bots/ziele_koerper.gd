extends "res://tests/bots/helfer.gd"
## Anflugziele, die um einen anderen Himmelskörper kreisen als die Erde. Die Ziele hier sind erfunden und stehen wie im
## Spiel unter GOALS einer Herausforderung.
const Challenges = preload("res://scripts/challenges/index.gd")
const MOND := Ship.MOND

## Zwei Ziele um den Mond: ein niedriges zum Hinfliegen, und eines so weit draußen, dass seine Zahlen auch an der Erde im All lägen.
class Mondziel extends "res://scripts/challenges/challenge.gd":
	const READY := true
	const GOALS := {
		"mondziel": {"name": "Mondziel", "r": 60000.0, "start": 0.7, "around": MOND},
		"mondfern": {"name": "Fernes Mondziel", "r": 150000.0, "start": 2.0, "around": MOND},
	}

	func begin(s, _view) -> void:
		s.targets.append_array(GOALS.keys())

	func wants(s, id: String) -> bool:
		return id in GOALS and not s.flags.has("dock_" + id)

	func arrive(s, id: String) -> bool:
		if id in GOALS: s.flags["dock_" + id] = true
		return id in GOALS

func t_ziele_koerper() -> void:
	Challenges.scripts["mondziel"] = Mondziel; Challenges.with_goals(Ship.TARGETS)
	places(); foreign(); nearby(); foresight()
	fly(12000.0, 0.0); fly(80000.0, 5000.0); fly_by_hand()
	Challenges.scripts.erase("mondziel"); Ship.TARGETS.erase("mondziel"); Ship.TARGETS.erase("mondfern")
	verdict("ZIELE_KOERPER")

func _ship(id: String, epoch := 0.0) -> Ship:
	var s := Ship.new(["kapsel", "tank_m", "tank_m", "funke"], {"computer": 3}); s.challenges["mondziel"].begin(s, null)
	s.epoch = epoch; s.target = id; s.grounded = false; s.ignited = true; s.throttle = 0.0; s.heat_proof = true; return s

## Setzt das Schiff neben den Ort, den das Ziel im Bereich seines Körpers hat, mit gleichem Tempo.
func _beside(s: Ship, id: String, body: int) -> void:
	var at: Array = Ship.target_state(id, s.now()); s.body = body
	s.x = at[0] + 500.0; s.y = at[1]; s.vx = at[2]; s.vy = at[3]

## Wo die Ziele stehen, und wie weit sie vom Schiff weg sind.
func places() -> void:
	for l in [["station", 160000.0, 0.4], ["wrack", 220000.0, -1.2], ["notruf", 190000.0, 2.1]]:
		var w: float = -sqrt(9.81e10 / (l[1] * l[1] * l[1])); var a: float = l[2] + w * 777.0
		check(Ship.target_state(l[0], 777.0) == [l[1] * cos(a), l[1] * sin(a), -l[1] * w * sin(a), l[1] * w * cos(a)], "%s kreist nicht mehr wie bisher um die Erde" % l[0])
	var st: Array = Ship.target_state("mondziel", 777.0); var speed := sqrt(st[2] * st[2] + st[3] * st[3])
	check(absf(speed - sqrt(Ship.MU[MOND] / 60000.0)) < 0.001, "Falsches Tempo um den Mond: %.2f m/s" % speed)
	# Derselbe Ort, einmal vom Mond und einmal von der Erde aus gerechnet
	var s := _ship("mondziel", 777.0); _beside(s, "mondziel", MOND); s.vx += 3.0; var here: Array = s.target_relative("mondziel")
	var m: Array = Ship.moon_state(s.now()); s.body = Ship.ERDE; s.x += m[0]; s.y += m[1]; s.vx += m[2]; s.vy += m[3]; var there: Array = s.target_relative("mondziel")
	check(absf(here[4] - 500.0) < 0.001 and absf(here[5] - 3.0) < 0.001, "Abstand am Mond falsch: %s" % [here])
	for i in 6: check(absf(here[i] - there[i]) < 0.001, "Von der Erde aus steht das Ziel woanders: %s statt %s" % [there, here])

## Gleiche Zahlen im Bereich des falschen Körpers sind kein Treffer.
func foreign() -> void:
	for l in [["mondfern", MOND, true], ["mondfern", Ship.ERDE, false], ["station", Ship.ERDE, true], ["station", MOND, false]]:
		var s := _ship(l[0], 50.0)
		s.berth = func(_uid): return {}
		s.challenges["docking"].depot = 1.0; s.bottom()["fuel"] = 0.1
		_beside(s, l[0], l[1]); s.predict(); var phase := s.dock_phase(); s._step(D); var hit: bool = s.flags.has("dock_" + l[0]) or s.flags.has("refuel")
		var word := "%s im Bereich von %s" % [l[0], Ship.Bodies.LIST[l[1]]["name"]]
		check(hit == l[2], "%s: angekommen %s" % [word, hit]); check(phase.is_empty() != l[2], "%s: Dockrechner sagt %s" % [word, phase])
		check((s.closest_dist < 1000.0) == l[2], "%s: Vorhersage %.0f m" % [word, s.closest_dist])

## Der Anflug beginnt dort, wo es zur Größe der Bahn passt: an der Station bei 60 km, um den Mond auf 60 km Bahnradius bei 22,5 km.
## Lagehilfe, Dockrechner und die Marke zum Vorspulen halten sich daran.
func nearby() -> void:
	for l in [["station", Ship.ERDE, 59000.0, true, false], ["station", Ship.ERDE, 61000.0, false, false], ["station", Ship.ERDE, 39000.0, true, true],
			["mondziel", MOND, 30000.0, false, false], ["mondziel", MOND, 22000.0, true, true], ["mondfern", MOND, 55000.0, true, false], ["mondfern", MOND, 57000.0, false, false]]:
		var s := _ship(l[0], 50.0); _beside(s, l[0], l[1]); var out: float = 1.0 + l[2] / Ship.TARGETS[l[0]]["r"]
		var at: Array = Ship.target_state(l[0], s.now()); s.x = at[0] * out; s.y = at[1] * out
		var word := "%s, %d km" % [l[0], int(l[2] / 1000.0)]; var phase := s.dock_phase()
		check(phase.is_empty() != l[3], "%s: Dockrechner sagt %s" % [word, phase])
		var modes := []
		for i in 6: s.cycle_sas(); modes.append(s.sas)
		check((6 in modes) == l[4] and not 4 in modes, "%s: Lagehilfen %s" % [word, modes])
		s.event_list = []; s.closest_dist = l[2]; s._add_closest(); check(s.event_list.is_empty() != l[3], "%s: Marken %s" % [word, s.event_list])

## Von der Erde kommend sagt die Vorhersage die Annäherung im Mondbereich voraus. Danach fliegt das Schiff die Bahn wirklich.
## Vor der Grenze rechnet sie mit Schritten von rund zwei Minuten und wechselt den Bereich deshalb etwas zu spät, dahinter stimmt der Abstand auf 100 m.
func foresight() -> void:
	var s := _ship("mondziel", 300.0); var m: Array = Ship.moon_state(s.now()); var a := atan2(m[1], m[0]) + PI
	s.x = m[0] + cos(a) * 200000.0; s.y = m[1] + sin(a) * 200000.0
	s.vx = m[2] - cos(a) * 150.0 - sin(a) * 60.0; s.vy = m[3] - sin(a) * 150.0 + cos(a) * 60.0
	s.predict(); check(s.body == Ship.ERDE and not s.encounter.is_empty(), "Die Bahn führt nicht zum Mond")
	check(s.window_time() == INF and s.nav_plan().is_empty(), "Startfenster in einem fremden Bereich: %s" % [s.nav_plan()])
	var told := s.closest_dist; var when := s.closest_time; var best := INF; var at := 0.0; var near := INF; var near_when := 0.0; s.coasting = true
	while s.t < when + 200.0 and s.outcome == "":
		s._step(0.25)
		if near == INF and s.body == MOND: s.predict(); near = s.closest_dist; near_when = s.closest_time
		var d: float = s.target_relative("mondziel")[4]
		if d < best: best = d; at = s.t
	print("VORHERSAGE %.0f m nach %.0f s, im Mondbereich %.0f m nach %.0f s, geflogen %.0f m nach %.0f s" % [told, when, near, near_when, best, at])
	check(s.body == MOND and absf(told - best) < 3000.0 and absf(when - at) < 30.0, "Vorhersage %.0f m nach %.0f s, geflogen %.0f m nach %.0f s" % [told, when, best, at])
	check(absf(near - best) < 100.0 and absf(near_when - at) < 10.0, "Vorhersage im Mondbereich %.0f m nach %.0f s, geflogen %.0f m nach %.0f s" % [near, near_when, best, at])

## Aus einer Mondumlaufbahn zum Ziel, nur nach den Ansagen des Bordcomputers und mit den Tasten, die Spieler haben.
func fly(high: float, epoch: float) -> void:
	var s := _ship("mondziel", epoch); moon_orbit(s, high)
	print("MONDZIEL aus %d km, dv %d, Vorspulen %s, Ansage %s" % [int(high / 1000.0), int(s.delta_v()), skip(s, "Startfenster"), s.nav_plan()])
	var g := 0
	while not s.nav_burn and g < 60 * 200: frame(s, g); g += 1
	check(s.nav_burn, "Kein Startfenster am Mond")
	while s.nav_burn and g < 60 * 400:
		s.throttle = 1.0 if absf(s.transfer_dv()) > 15.0 else 0.2
		frame(s, g); g += 1
	s.throttle = 0.0; s.update(D); s.predict()
	print("  Annäherung %d m mit %d m/s, Vorspulen %s, Lage %s" % [int(s.closest_dist), int(s.closest_speed), skip(s, "Ann"), Ship.SAS_NAMES[s.sas]])
	s.sas = 6; g = 0
	while not s.flags.has("dock_mondziel") and g < 60 * 900 and s.delta_v() > 0.0 and s.outcome == "":
		var p: Array = s.dock_phase(); var word: String = p[0] if not p.is_empty() else "nichts"
		var rel: Array = s.target_relative("mondziel"); var want := atan2(rel[1], rel[0]) if word == "hin" else atan2(-rel[3], -rel[2])
		s.throttle = (1.0 if word == "bremsen" else 0.3) if word in ["bremsen", "hin"] and absf(angle_difference(s.ang, want)) < 0.3 else 0.0
		frame(s, g); g += 1
	var e: Array = s.target_relative("mondziel")
	print("  angekommen %s nach %d s, Abstand %d m, Tempo %.1f m/s, dv %d" % [s.flags.has("dock_mondziel"), int(s.t), int(e[4]), e[5], int(s.delta_v())])
	check(s.flags.has("dock_mondziel") and s.body == MOND and s.outcome == "", "Aus %d km nicht am Mondziel angekommen: %d m, %.1f m/s, %s" % [int(high / 1000.0), int(e[4]), e[5], s.outcome])

## Mit dem ersten Bordcomputer gibt es weder Dockrechner noch „Docken“. Dann führen „Ziel bremsen“, „Zum Ziel“ und Steuerdüsen hin.
func fly_by_hand() -> void:
	var s := Ship.new(["kapsel", "duesen", "tank_m", "luna"], {"computer": 1}); s.challenges["mondziel"].begin(s, null)
	s.target = "mondfern"; s.grounded = false; s.ignited = true; moon_orbit(s, 8000.0); skip(s, "Startfenster"); var g := 0
	check(s.nav_plan().is_empty() and s.dock_phase().is_empty(), "Der erste Bordcomputer kann zu viel")
	while s.window_time() > 1.0 and s.window_time() < INF and g < 60 * 600: s._step(D); g += 1
	while s.transfer_dv() > 0.3 and s.delta_v() > 0.0:
		s.sas = 1; s.ang = atan2(s.vy, s.vx); s.throttle = 1.0 if s.transfer_dv() > 15.0 else 0.1; s._step(D)
	off(s); s.predict(); var told := s.closest_dist; skip(s, "Ann"); g = 0
	check(told < 8000.0, "Das Startfenster führt am Ziel vorbei: %d m" % int(told))
	while not s.flags.has("dock_mondfern") and g < 60 * 900 and s.outcome == "":
		var r: Array = s.target_relative("mondfern"); var closing: float = (r[0] * r[2] + r[1] * r[3]) / r[4]
		if r[4] > Ship.DOCK_DIST * 0.9 and closing < 10.0: s.sas = 5; s.throttle = 0.3
		elif r[4] < 6000.0 or closing <= 0.0: s.sas = 4; s.throttle = 1.0 if r[5] > 12.0 and r[4] < 2000.0 + r[5] * r[5] / 4.0 else 0.0
		else: s.throttle = 0.0
		s._step(D); g += 1
	var e: Array = s.target_relative("mondfern"); print("VON HAND angekommen %s nach %d s, Annäherung %d m, Abstand %d m, Tempo %.1f m/s" % [s.flags.has("dock_mondfern"), g / 60, int(told), int(e[4]), e[5]])
	check(s.flags.has("dock_mondfern") and s.body == MOND, "Von Hand kommt niemand am fernen Mondziel an")
