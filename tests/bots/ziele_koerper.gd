extends "res://tests/bots/helfer.gd"
## Ziele, die um einen anderen Körper als die Erde kreisen. Das Ziel "boje" am Mond gibt es nur hier.

const Challenges = preload("res://scripts/challenges/index.gd")
const Bodies = preload("res://scripts/bodies.gd")

## Nimmt die Boje an und merkt sich, dass jemand da war.
class Boje extends "res://scripts/challenges/challenge.gd":
	const READY := true
	const GOALS := {"boje": {"name": "Boje", "r": 120000.0, "start": 0.7, "around": Bodies.MOND}}
	func wants(s, id: String) -> bool: return id == "boje" and not s.flags.has("dock_boje")
	func arrive(s, id: String) -> bool:
		if id == "boje": s.flags["dock_boje"] = true
		return id == "boje"

func t_ziele_koerper() -> void:
	Challenges.scripts["boje"] = Boje; Challenges.with_goals(Ship.TARGETS)
	places()
	from_earth()
	for level in [1, 3]: from_moon_orbit(level)
	Challenges.scripts.erase("boje"); Ship.TARGETS.erase("boje")
	verdict("ZIELE UM ANDERE KÖRPER")

## Wo ein Ziel steht, von jedem Körper aus gesehen.
func places() -> void:
	var s = Ship.new(["kapsel", "tank_m", "luna"], COMP); s.epoch = 5000.0; s.targets.append("boje")
	check(Ship.target_body("station") == Bodies.ERDE and Ship.target_body("mond") == Bodies.ERDE, "Ohne Angabe kreist ein Ziel nicht um die Erde")
	check(Ship.target_state("station", 5000.0) == Ship.circle_state(Bodies.ERDE, 160000.0, 0.4, 5000.0), "Die Station hat ihren Ort gewechselt")
	var m := Ship.moon_state(5000.0); var own := Ship.target_state("boje", 5000.0); var far := Ship.target_state("boje", 5000.0, Bodies.ERDE)
	check(absf(Vector2(own[0], own[1]).length() - 120000.0) < 1.0, "Die Boje kreist nicht um den Mond: %s" % [own])
	for i in 4: check(absf(far[i] - own[i] - m[i]) < 0.001, "Von der Erde aus steht die Boje falsch: %s statt %s" % [far, own])
	check(s.target_relative("boje").size() == 6, "Von der Erde aus ist die Boje nicht zu sehen")
	s.body = Bodies.MOND; s.grounded = false; s.x = own[0] + 300.0; s.y = own[1]; s.vx = own[2]; s.vy = own[3]
	var rel: Array = s.target_relative("boje"); check(absf(rel[4] - 300.0) < 0.01 and rel[5] < 0.001, "Am Mond stimmt der Abstand nicht: %s" % [rel])
	check(s.target_relative("station").is_empty() and s.target_relative("mond").is_empty(), "Vom Mond aus ist ein Ziel an der Erde zu sehen")

## Auf dem Weg zum Mond: Die Vorhersage sucht die Annäherung erst im Bereich des Mondes, ein Startfenster gibt es noch nicht.
func from_earth() -> void:
	var a = make(["kapsel", "messgeraet", "tank_m", "luna", "trenner", "tank_l", "merkur"], {"computer": 3}); var s = a[0]
	s.targets.append("boje"); orbit(s); skip(s, "Startfenster")
	s.target = "boje"; s.predict(); check(s.window_time() == INF and s.nav_plan().is_empty() and s.dock_phase().is_empty(), "Der Bordcomputer rechnet von der Erde aus mit der Bahn der Boje")
	check(s.closest_dist == INF, "Die Vorhersage misst die Boje im Bereich der Erde")
	while s.orbit()[0] < Ship.MOON_DIST - 120000.0 and s.delta_v() > 0.0: burn(s, atan2(s.vy, s.vx))
	off(s); s.predict(); check(not s.encounter.is_empty() and s.closest_dist < 400000.0, "Keine Annäherung hinter dem Eintritt: %s" % s.closest_dist)
	var said: float = s.closest_dist; var when: float = s.closest_time
	skip(s, "Mondbereich"); check(s.body == Bodies.MOND, "Der Mond wird nicht erreicht")
	var real := INF
	while s.t < when + 60.0 and s.outcome == "": s.coasting = true; s._step(0.25); real = minf(real, s.target_relative("boje")[4])
	print("VON DER ERDE vorhergesagt ", int(said), " m, geflogen ", int(real), " m"); check(absf(real - said) < 0.1 * said + 500.0, "Vorhersage der Annäherung falsch: %d statt %d m" % [said, real])

## Von einer tiefen Mondbahn nach oben zur Boje, nach den Ansagen des Startfensters.
func from_moon_orbit(level: int) -> void:
	var a = make(["kapsel", "duesen", "tank_m", "luna"], {"computer": level}); var s = a[0]
	s.targets.append("boje"); s.target = "boje"; moon_orbit(s, 8000.0)
	print("BOJE computer ", level, " dv ", int(s.delta_v()), " skip ", skip(s, "Startfenster"), " ansage ", s.nav_plan())
	var g := 0
	while s.window_time() > 1.0 and s.window_time() < INF and g < 60 * 600: s._step(D); g += 1
	while s.transfer_dv() > 0.3 and s.delta_v() > 0.0:
		s.sas = 1; s.ang = atan2(s.vy, s.vx); s.throttle = 1.0 if s.transfer_dv() > 15.0 else 0.1; s._step(D)
	off(s); s.predict(); print("  naechste Annaeherung ", int(s.closest_dist), " m mit ", int(s.closest_speed), " m/s; skip ", skip(s, "Ann"))
	check(s.closest_dist < 8000.0, "Das Startfenster führt an der Boje vorbei: %d m" % s.closest_dist)
	g = 0; s.sas = 4
	while not s.flags.has("dock_boje") and g < 60 * 900 and s.outcome == "":
		g += 1
		var r: Array = s.target_relative("boje"); var closing: float = (r[0] * r[2] + r[1] * r[3]) / r[4]
		if r[4] > 2500.0 and closing < 10.0: s.sas = 5; s.throttle = 0.3
		elif r[4] < 6000.0 or closing <= 0: s.sas = 4; s.throttle = 1.0 if r[5] > 12.0 and r[4] < 200.0 + r[5] * r[5] / 4.0 + 1800.0 else 0.0
		else: s.throttle = 0.0
		s._step(D)
	var e: Array = s.target_relative("boje"); print("  angekommen ", s.flags.has("dock_boje"), " nach ", g / 60, " s, dist ", int(e[4]), " v ", int(e[5]), " dv ", int(s.delta_v()))
	check(s.flags.has("dock_boje") and s.body == Bodies.MOND, "Mit Computer %d kommt niemand an der Boje an" % level)
