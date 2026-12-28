extends RefCounted
## Der Bordcomputer: rechnet Flugpläne auf der wirklichen Bahn, sagt an oder fliegt selbst.
##
## Ein Plan ist immer eine Brennphase nach der anderen. Jede ist ein Tempo, das noch fehlt (gap, ein Vektor), und eine Zeit. Während der
## Brennphase rechnet der Computer den fehlenden Rest ständig neu, so wie es die echten Bordrechner machen. Deshalb gleicht er aus, wenn
## jemand zu früh, zu spät oder schief zündet, und alle drei Stufen benutzen denselben Plan:
##   autopilot   fliegt ihn selbst
##   navigator   sagt jeden Schritt an und hält die Nase in die richtige Richtung, Schub geben die Spieler
##   flugplan    nennt nur Zeit, Richtung und m/s
## „klassisch“ gibt es hier nicht: Dann hat das Schiff keinen pilot, und die Ansagen kommen wie früher aus ship.gd.
##
## Er kennt Erde und Mond samt allem, was um sie kreist. Weiter draußen schweigt er, dort gelten die Ansagen der Herausforderungen.
## s ist immer das Schiff und wird nie gespeichert.

const Bodies = preload("res://scripts/bodies.gd")
const Orbits = preload("res://scripts/orbits.gd")
const Parts = preload("res://scripts/parts.gd")
const Rehearsal = preload("res://scripts/rehearsal.gd")

const AUTO := "autopilot"
const NAVI := "navigator"
const PLAN := "flugplan"
const LEGACY := "klassisch"
const MODES := [AUTO, NAVI, PLAN, LEGACY]
const NAMES := {AUTO: "Autopilot", NAVI: "Navigator", PLAN: "Flugplan", LEGACY: "Klassisch"}

const ERDE := Bodies.ERDE
const MOND := Bodies.MOND
const LOW_ORBIT := 27000.0          # Höhe der ersten Umlaufbahn
const MOON_ORBIT := 15000.0         # so hoch über dem Mond kreist man vor der Landung
const SAFE := 1500.0                # so weit über der Luft gilt eine Bahn als sicher
const TURN_TIME := 12.0             # so lange vor dem Zünden endet das Vorspulen, Zeit zum Drehen
const PER_STEP := 40                # so viele Wege prüft die Suche in einem Rechenschritt

## Was der Computer an Zielen kennt, und ab welcher Stufe der Forschung Flugcomputer.
const GOALS := {"orbit": ["Erdumlaufbahn", 0], "heim": ["Heim zur Erde", 0], "mond": ["Mondumlaufbahn", 2], "landung": ["Mondlandung", 3]}
const TARGET_LEVEL := 2
const DOCK_LEVEL := 3
const SOFT := 12.0                  # m/s, so schnell darf es am Schirm höchstens aufsetzen

var mode := NAVI
var goal := "orbit"
var engaged := false                # der Autopilot hat das Steuer
var tell: Array = []                # Ansage: [Text, Zusatz, dringend]
var aim := NAN                      # dorthin soll die Nase
var push := 0.0                     # so viel Schub soll sein, 0 bis 1
var burn := {}                      # die nächste oder laufende Brennphase, siehe _burn_at()
var trip := {}                      # der laufende Weg: {"id", "arrive": Flugzeit der Ankunft, ...}
var job := {}                       # laufende Suche nach dem besten Weg
var event: Array = []               # [Name, Flugzeit]: bis dahin darf man vorspulen
var done := false                   # Ziel erreicht
var stuck := ""                     # warum es nicht weitergeht
var landing := false
var spot := NAN                     # Winkel der Landestelle auf dem Mond
var fixes := 0                      # Korrekturen auf diesem Weg
var entry := NAN                    # tiefster Punkt der Heimkehrbahn über dem Boden
var stage_wait := 0.0
var soft := false                   # der Schirm trägt das Schiff, zuletzt gerechnet zur Flugzeit soft_at
var soft_at := 0.0
var closing := false                # beim Anflug wird gerade gebremst oder beschleunigt
var last_body := ERDE
var tick := 1.0 / 60.0
var gas := 0.0                      # angesagter Schub bei der Landung, in groben Stufen
var gas_for := 0.0                  # so lange gilt er noch mindestens
var ahead = null                    # Probeflug im Kopf, siehe rehearsal.gd


func _init(how := NAVI) -> void:
	mode = how
	engaged = how == AUTO


# --- Bedienung ---------------------------------------------------------------

## Alle Ziele, die dieser Flug hat, in der Reihenfolge zum Durchschalten.
func goals(s) -> Array:
	var level: int = s.computer_level()
	var out: Array = []
	for id in GOALS if s.body in [ERDE, MOND] else {}:      # weiter draußen heißt der Heimweg „Erde“ und steht unter den Zielen des Schiffs
		if level >= GOALS[id][1] and (id != "orbit" or s.body == ERDE) and (id != "heim" or not s.grounded or not s.at_home()):
			out.append(id)
	for id in s.targets:
		if id != "mond" or level < TARGET_LEVEL:      # anpeilen geht immer, den Weg plant erst ein besserer Computer
			out.append(id)
	return out


func goal_name(s, id := goal) -> String:
	return GOALS[id][0] if GOALS.has(id) else s.TARGETS[id]["name"]


func choose(s, id: String) -> void:
	goal = id
	if not GOALS.has(id):
		s.target = id
	elif s.target != "mond":
		s.target = "mond"
	forget()
	done = false
	ahead = null
	engaged = mode == AUTO and s.grounded and s.at_home() and knows(s)
	if mode == NAVI and knows(s):
		s.sas = 7
	elif s.sas == 7:
		s.sas = 0


## Das naheliegende erste Ziel: Wer ein Bauteil bringt, will zu dessen Bauplatz, sonst erst einmal in die Umlaufbahn.
func first_goal(s) -> void:
	var docking = s.challenges.get("docking")
	if not s.grounded and s.target != "mond":
		choose(s, s.target)             # mitten im Flug und beim Start an der Raumwerft bleibt es beim gewählten Ziel
	elif s.at_home() and s.computer_level() >= TARGET_LEVEL and docking != null and s.targets.any(func(id: String) -> bool: return id != "mond" and docking.wants(s, id)):
		choose(s, s.targets.filter(func(id: String) -> bool: return id != "mond" and docking.wants(s, id))[0])
	elif s.at_home() and s.computer_level() >= DOCK_LEVEL and s.has_payload("modul") and Parts.part(s.find_payload("modul")).get("place", "") == "l":
		choose(s, "landung")            # ein Bauteil der Mondbasis
	else:
		choose(s, "orbit" if s.body == ERDE else "heim")


func cycle(s) -> void:
	var all := goals(s)
	choose(s, all[(all.find(goal) + 1) % all.size()])


## Verwirft den Plan, zum Beispiel weil jemand selbst geflogen ist. Der nächste Schritt rechnet neu.
func forget() -> void:
	burn = {}
	trip = {}
	job = {}
	event = []
	tell = []
	stuck = ""
	landing = false
	spot = NAN
	fixes = 0
	entry = NAN
	closing = false
	push = 0.0
	aim = NAN


## Gibt dem Autopiloten das Steuer oder nimmt es ihm.
func toggle(s) -> void:
	if engaged:
		release(s)
	else:
		forget()
		engaged = true
		ahead = null


func release(s) -> void:
	engaged = false
	s.throttle_input = 0.0
	s.turn_input = 0.0
	s.strafe = false
	if s.busy == null:
		s.sas = 0


## Ist das ein Flug, den er kennt? Zu Mars, Asteroid und Sonne nicht, und gemeinsame Manöver gehören den Spielern.
func knows(s) -> bool:
	if not s.body in [ERDE, MOND] or s.finishing:
		return false
	if s.busy != null:
		return s.busy == s.challenges.get("docking") and s.computer_level() >= DOCK_LEVEL
	if GOALS.has(goal):
		return s.computer_level() >= GOALS[goal][1]
	return not s.TARGETS[goal].has("body") and s.computer_level() >= TARGET_LEVEL


## Hält er die Nase? Als Navigator nur, solange die Lagehilfe auf „Nach Plan“ steht.
func steers(s) -> bool:
	return not is_nan(aim) and s.chute_open <= 0.0 and knows(s) and (engaged or mode != PLAN and s.sas == 7)


## Fliegt den Plan im Hintergrund schon einmal durch, ein Stück je Bild. Danach steht fest, ob der Treibstoff reicht.
func look_ahead(s) -> void:
	if s.outcome != "" or s.busy != null or not knows(s) or done:
		return
	if ahead == null:
		ahead = Rehearsal.new(s, goal)
	ahead.run()


## Was der Probeflug ergeben hat: [Text, geht es auf], [] solange er noch läuft.
func outlook() -> Array:
	return ahead.verdict() if ahead != null else []


## Das Ergebnis des Probeflugs, solange es für eine Entscheidung nützt: auf der Rampe und kurz nach der Wahl eines Ziels.
func verdict(s) -> Array:
	if ahead == null or done or s.busy != null:
		return []
	if not s.grounded and ahead.on_pad:
		return []
	if not ahead.over:
		return ["Probeflug läuft ...", true]
	if ahead.told < 0.0:
		ahead.told = s.t
	return outlook() if s.grounded or s.t < ahead.told + 25.0 else []


## Soll der Pfeil zeigen, wohin die Nase muss?
func points(s) -> bool:
	return not is_nan(aim) and not done and s.busy == null and not s.grounded and s.chute_open <= 0.0 and knows(s) and absf(angle_difference(s.ang, aim)) > 0.03


## Die Bahn nach der nächsten Brennphase, vom Zünden bis zum Ziel oder einmal herum. Leer, wenn nichts geplant ist.
func route(s) -> PackedVector2Array:
	var out := PackedVector2Array()
	if burn.is_empty() or burn["live"] or s.t > burn["at"]:
		return out
	if burn.has("route"):
		return burn["route"]
	var mu: float = s.MU[s.body]
	var from := Orbits.coast(mu, _state(s), burn["at"] - s.t)
	var after := [from[0], from[1], from[2] + burn["first"][0], from[3] + burn["first"][1]]
	var o := Orbits.shape(mu, after)
	var time: float = TAU / o["n"] if o["a"] > 0.0 else 6000.0
	if burn["when"] > burn["at"]:
		time = minf(time, burn["when"] - burn["at"])
	for i in 121:
		var p := Orbits.coast(mu, after, time * i / 120.0)
		var r := sqrt(p[0] * p[0] + p[1] * p[1])
		if i > 0 and (r < s.RADIUS[s.body] or r > Bodies.soi(s.body)):
			break
		out.append(Vector2(p[0], p[1]))
	burn["route"] = out
	return out


# --- Rechnen in jedem Schritt --------------------------------------------------

func step(s, dt: float) -> void:
	if s.outcome != "" or not knows(s):
		if engaged and s.busy != null:
			release(s)                  # die letzten Meter an Ring und Asteroid gehören den Spielern
		tell = []
		event = []
		aim = NAN
		return
	if s.busy != null:
		_dock(s)
		return
	if s.body != last_body:
		last_body = s.body
		burn = {}
		job = {}
		event = []
		fixes = 0
		if trip.get("id", "") != goal or not trip.has("arrive"):
			trip = {}
	stage_wait -= dt
	tick = dt
	if s.coasting:
		return
	push = 0.0
	_think(s)
	if engaged:
		_fly(s)
	elif push > 0.0 and s.ignited and Parts.seg_fuel(s.bottom()) <= 0.0 and s.bottom()["booster_fuel"] <= 0.0 and _fuel_above(s):
		_say("Stufe leer: abwerfen", "Die Stufentaste zündet gleich die nächste.", true)


## Der Schub dieses Schritts, den das Schiff wirklich gespürt hat.
func felt(ax: float, ay: float, dt: float) -> void:
	if burn.get("live", false):
		burn["gap"][0] -= ax * dt
		burn["gap"][1] -= ay * dt


func _think(s) -> void:
	if done and not _slipped(s):
		_say("Ziel erreicht: %s" % goal_name(s), "Mit der Zieltaste wählt ihr das nächste Ziel.")
		event = []
		return
	done = false
	if not job.is_empty():
		_search(s)
		return
	if not burn.is_empty():
		_follow(s)
		return
	event = []
	if s.grounded:
		_on_ground(s)
	elif s.body == ERDE:
		_at_earth(s)
	else:
		_at_moon(s)


## Hat sich nach dem Ankommen etwas geändert, sodass wieder etwas zu tun ist?
func _slipped(s) -> bool:
	var o := Orbits.shape(s.MU[s.body], _state(s))
	return goal in ["orbit", "mond"] and o["low"] < s.RADIUS[s.body] + (s.ATMO + 200.0 if s.body == ERDE else 1500.0) and not s.grounded


func _on_ground(s) -> void:
	aim = s.up_angle()
	if s.at_home():
		if goal == "heim":
			goal = "orbit"
		_say("Startklar: %s" % goal_name(s), "Mit der Zieltaste wählt ihr ein anderes Ziel.")
	elif goal == "landung":
		done = true
	else:
		push = 1.0
		_say("Abheben: Vollgas", "Danach langsam zur Seite neigen.", true)


func _at_earth(s) -> void:
	var o := Orbits.shape(s.MU[ERDE], _state(s))
	if goal == "heim":
		_home(s, o)
	elif o["low"] < s.RADIUS[ERDE] + s.ATMO + SAFE:
		_climb(s, o, LOW_ORBIT)
	elif goal == "orbit":
		if o["a"] < 0.0 or o["high"] > s.MOON_DIST * 0.7:
			_round_off(s, "Umlaufbahn einfangen")
		else:
			done = true
	elif _around(s) == MOND:
		_to_moon(s)
	else:
		_to_target(s)


func _at_moon(s) -> void:
	var o := Orbits.shape(s.MU[MOND], _state(s))
	var caught: bool = o["a"] > 0.0 and o["high"] < Bodies.soi(MOND) * 0.6
	if landing:
		_descend(s)
	elif not caught and _around(s) == MOND:
		_arrive_at_moon(s, o)
	elif o["low"] < s.RADIUS[MOND] + 3000.0 and caught:
		_climb(s, o, 13000.0)
	elif _around(s) != MOND:
		_leave_moon(s, o)
	elif o["high"] > s.RADIUS[MOND] + 60000.0:
		_round_off(s, "Mondumlaufbahn abrunden")
	elif goal == "landung":
		_begin_landing(s)
	elif goal == "mond":
		done = true
	else:
		_to_target(s)


## Um welchen Himmelskörper geht es am Ende?
func _around(s) -> int:
	if GOALS.has(goal):
		return MOND if goal in ["mond", "landung"] else ERDE
	return s.target_body(goal)


# --- Brennphasen ---------------------------------------------------------------

## Plant eine Brennphase, deren Mitte bei der Flugzeit mid liegt.
## kind: "ort" = danach muss das Schiff zur Zeit when am Ort to sein, "rund" = Kreisbahn, "fest" = genau dieses Tempo dazu.
func _burn_at(s, title: String, why: String, gap: Array, mid: float, kind := "fest", to := [], when := 0.0) -> void:
	var size := _len(gap)
	burn = {"title": title, "why": why, "gap": gap.duplicate(), "first": gap.duplicate(), "size": size, "kind": kind, "to": to, "when": when,
		"at": maxf(mid - burn_time(s, size) * 0.5, s.t), "live": false, "idle": 0.0, "fresh": 0.0, "words": _way(s, gap, mid)}
	event = [title, burn["at"] - (TURN_TIME if burn["at"] - s.t > TURN_TIME else 0.0)]


func _follow(s) -> void:
	var g: Array = burn["gap"]
	aim = atan2(g[1], g[0])
	var left: float = burn["at"] - s.t
	event = [burn["title"], burn["at"] - 6.0]
	if s.delta_v() < 0.5:
		stuck = "Der Treibstoff ist leer"
		_say(stuck, "Es fehlen noch %d m/s für: %s" % [ceili(_len(g)), burn["title"]], true)
		if engaged and s.body == ERDE and s.orbit()[1] < s.ATMO - 6000.0 and goal != "heim":
			choose(s, "heim")           # Es geht ohnehin hinunter, dann wenigstens am Schirm
			engaged = true
		elif engaged:
			release(s)
		return
	if left > 0.0 and burn["kind"] == "ort" and s.delta_v() < burn["size"] - 2.0:
		stuck = "Zu wenig Treibstoff: %d m/s nötig, %d übrig" % [ceili(burn["size"]), int(s.delta_v())]
		_say(stuck, "Der Computer zündet nicht. Wählt ein anderes Ziel oder „Heim zur Erde“.", true)
		if engaged:
			release(s)
		return
	if mode == PLAN:
		_say("Bei %s: %d m/s %s" % [clock(burn["at"]), roundi(burn["size"]), burn["words"]], "%s. Flugzeit jetzt %s." % [burn["title"], clock(s.t)])
	if left > 0.0:
		if mode != PLAN:
			_say("%s in %s: %d m/s" % [burn["title"], clock(left), roundi(burn["size"])], "%s, %s. %s" % [_cap(burn["words"]), "etwa %d s Vollgas" % ceili(burn_time(s, burn["size"])), burn["why"]])
		return
	burn["live"] = true
	var a := maxf(s._full_accel(), 0.05)
	# Beim Ausbrennen nichts mehr neu rechnen, sonst jagt die Nase den letzten Zentimetern hinterher
	if s.t >= burn["fresh"] and _len(g) > maxf(3.0, burn["size"] * 0.04):
		burn["fresh"] = s.t + 0.2
		_refresh(s)
		g = burn["gap"]
		aim = atan2(g[1], g[0])
	var rest := _len(g)
	var aligned := absf(angle_difference(s.ang, aim)) < 0.12
	push = clampf(rest / (a * 0.6), 0.02, 1.0) if aligned else 0.0
	burn["idle"] = 0.0 if s.thrust_now > 0.0 else burn["idle"] + tick
	if mode == PLAN:
		_say("Zünden: noch %d m/s %s" % [ceili(rest), burn["words"]], burn["title"], true)
	else:
		if rest > a * 1.5:
			_say("JETZT VOLLGAS: noch %d m/s" % ceili(rest), "%s. Bei 0 den Schub aus." % _cap(burn["words"]), true)
		else:
			_say("Schub zurück: noch %.1f m/s" % rest, "Bei 0 den Schub aus.", true)
	var over: bool = g[0] * burn["first"][0] + g[1] * burn["first"][1] <= 0.0
	if rest < 0.15 or over or burn["idle"] > 1.5 and rest < maxf(2.5, burn["size"] * 0.03):
		burn = {}
		event = []
		push = 0.0
	elif burn["idle"] > maxf(12.0, burn_time(s, burn["size"]) * 0.5):
		# Zündung verpasst: von vorn rechnen, statt einem alten Plan nachzulaufen
		forget()


## Rechnet neu, wie viel Tempo von hier aus noch fehlt.
func _refresh(s) -> void:
	var here := _state(s)
	match burn["kind"]:
		"ort":
			var w := Orbits.reach(s.MU[s.body], here, burn["to"], burn["when"] - s.t, _spin(here))
			if not w.is_empty():
				burn["gap"] = [w[0] - here[2], w[1] - here[3]]
		"rund":
			burn["gap"] = _to_circle(s.MU[s.body], here)


## So viel fehlt hier zur Kreisbahn.
static func _to_circle(mu: float, at: Array) -> Array:
	var r := sqrt(at[0] * at[0] + at[1] * at[1])
	var v := sqrt(mu / r) * _spin(at)
	return [-at[1] / r * v - at[2], at[0] / r * v - at[3]]


## Sekunden bei Vollgas für so viele m/s, über alle Stufen.
static func burn_time(s, dv: float) -> float:
	var rest: Array = s.segs.duplicate()
	var time := 0.0
	while not rest.is_empty() and dv > 0.0:
		var seg: Dictionary = rest[-1]
		var out := Parts.engine_output(seg, s.levels, 0.0)
		var fuel := Parts.seg_fuel(seg)
		if out[1] > 0.0 and fuel > 0.0:
			var m := Parts.total_mass(rest)
			var ve: float = out[0] / out[1]
			var most: float = ve * log(m / (m - fuel))
			time += m / out[1] * (1.0 - exp(-minf(dv, most) / ve))
			dv -= most
		rest.pop_back()
	return time


## Rundet am tiefsten oder höchsten Punkt ab, je nachdem, wo es gebraucht wird.
func _round_off(s, title: String) -> void:
	var here := _state(s)
	var mu: float = s.MU[s.body]
	var o := Orbits.shape(mu, here)
	var ground: float = s.RADIUS[s.body] + Bodies.atmo(s.body)
	var wait := Orbits.time_to(mu, here, o["low"] > ground + SAFE)
	if wait == INF:
		wait = 5.0
	_burn_at(s, title, "Danach ist die Bahn rund.", _to_circle(mu, Orbits.coast(mu, here, wait)), s.t + wait, "rund")


# --- Aufstieg --------------------------------------------------------------------

func _climb(s, o: Dictionary, high: float) -> void:
	var home: bool = s.body == ERDE
	var up: float = s.up_angle()
	var top: float = o["high"] - s.RADIUS[s.body]
	var way := -1.0 if absf(s.x * s.vy - s.y * s.vx) < s.radius() * 20.0 else _spin(_state(s))
	if s.delta_v() < 0.5 and Parts.seg_fuel(s.bottom()) <= 0.0:
		stuck = "Der Treibstoff reicht nicht für die Umlaufbahn"
		_say(stuck, "Wählt „Heim zur Erde“ oder öffnet den Schirm.", true)
		if engaged and home:
			choose(s, "heim")
			engaged = true
		return
	if trip.get("coast", false) and top < high - 1500.0:
		trip = {}
	if top < high and not trip.get("coast", false):
		var lean: float = pow(clampf((s.altitude() - 400.0) / 13000.0, 0.0, 1.0), 0.6) * 85.0 if home else clampf((s.clearance() - 60.0) / 500.0, 0.0, 1.0) * 80.0
		aim = up + way * deg_to_rad(lean)
		push = 1.0 if s.heat < 0.7 else 0.4
		if mode == PLAN:
			_say("Aufstieg: Vollgas, bis die Apoapsis bei %d km liegt" % int(high / 1000.0), "Ab 1 km langsam zur Seite neigen, ab 10 km fast waagerecht." if home else "Schnell zur Seite neigen.")
		else:
			_say("Vollgas, Nase %d° zur Seite" % (roundi(lean / 5.0) * 5) if lean > 2.0 else "Vollgas, gerade nach oben", "Apoapsis %d von %d km" % [int(maxf(top, 0.0) / 1000.0), int(high / 1000.0)], true)
		return
	trip = {"coast": true}
	aim = atan2(s.vy, s.vx)
	var here := _state(s)
	var mu: float = s.MU[s.body]
	var wait := Orbits.time_to(mu, here, false)
	if s.vertical_speed() < 0.0:
		wait = 0.0
	var there := Orbits.coast(mu, here, wait)
	var gap := _to_circle(mu, there)
	if home and s.in_atmosphere() and wait > burn_time(s, _len(gap)) * 0.5 + 4.0:
		_say("Schub aus, gleiten", "Am höchsten Punkt zündet ihr noch einmal: etwa %d m/s." % int(_len(gap)))
		return
	trip = {}
	_burn_at(s, "In die Umlaufbahn", "Danach fliegt ihr im Kreis.", gap, s.t + wait, "rund")


# --- Zu einem Ziel um denselben Himmelskörper ----------------------------------------

func _to_target(s) -> void:
	var rel: Array = s.target_relative(goal)
	if rel[4] < s.DOCK_DIST * 0.95 and rel[5] < s.DOCK_SPEED * 0.8:
		closing = false
		aim = atan2(rel[1], rel[0])
		done = not s._wants(goal) or trip.get("wait", 0.0) > 3.0
		trip["wait"] = trip.get("wait", 0.0) + tick
		_say("Angekommen: Schub aus", "%s: %.1f km entfernt" % [goal_name(s), rel[4] / 1000.0])
		return
	if rel[4] < 12000.0 or trip.has("arrive") and trip.get("near", false):
		_close_in(s, rel)
		return
	if not trip.has("arrive"):
		job = {"kind": "ziel", "i": 0, "best": [], "at": s.t, "from": _state(s), "grid": _grid(s, s.TARGETS[goal]["r"], 0.45, 1.7)}
		_search(s)
		return
	var left: float = trip["arrive"] - s.t
	var mu: float = s.MU[s.body]
	var here := _state(s)
	var there: Array = s.target_state(goal, s.epoch + trip["arrive"])
	var end := Orbits.coast(mu, here, left)
	var miss := Vector2(end[0] - there[0], end[1] - there[1]).length()
	var fast := Vector2(end[2] - there[2], end[3] - there[3]).length()
	var lead: float = 1.7 * fast / maxf(s._full_accel(), 0.1) * 0.5 + (miss + 3000.0) / maxf(fast, 5.0) + 10.0
	if miss > (700.0 if engaged else 1500.0) and left > maxf(lead, 100.0) and fixes < 4:
		fixes += 1
		var from := Orbits.coast(mu, here, 20.0)
		var w := Orbits.reach(mu, from, there, left - 20.0, _spin(here))
		if not w.is_empty() and Vector2(w[0] - from[2], w[1] - from[3]).length() < 60.0:
			_burn_at(s, "Kurs korrigieren", "Sonst verfehlt ihr das Ziel um %.1f km." % (miss / 1000.0), [w[0] - from[2], w[1] - from[3]], s.t + 20.0, "ort", there, trip["arrive"])
			return
	if left <= lead:
		trip["near"] = true
		_close_in(s, rel)
		return
	aim = atan2(there[3] - end[3], there[2] - end[2])
	_wait(s, "Ankunft", trip["arrive"] - lead, "%s in %s" % [goal_name(s), clock(left)], "Dort bremst ihr %d m/s ab. Kurs geht %.1f km daneben." % [int(fast), miss / 1000.0])


## Raster für die Suche: [früheste Abfahrt, Abstand der Abfahrten, ihre Zahl, kürzeste Flugzeit, Abstand der Flugzeiten, ihre Zahl]
func _grid(s, far: float, short: float, long: float) -> Array:
	var mu: float = s.MU[s.body]
	var o := Orbits.shape(mu, _state(s))
	var near: float = o["a"]
	var slow := absf(sqrt(mu / (near * near * near)) - sqrt(mu / (far * far * far)))
	var again := clampf(TAU / maxf(slow, 0.000001), 600.0, 9000.0)
	var half := PI * sqrt(pow((near + far) * 0.5, 3.0) / mu)
	return [s.t + 25.0, again / 44.0, 46, half * short, half * (long - short) / 9.0, 10]


## Die Suche läuft über mehrere Schritte, damit das Bild nicht stockt: erst ein Raster, dann vom Besten aus immer feiner.
func _search(s) -> void:
	_say("Rechnet den Weg: %s" % goal_name(s), "Gleich steht der Plan.")
	aim = atan2(s.vy, s.vx) if not s.in_atmosphere() else aim
	if job["kind"] == "heim":
		_search_home(s)
		return
	var g: Array = job["grid"]
	var many: int = g[2] * g[5]
	for k in PER_STEP:
		var i: int = job["i"]
		job["i"] += 1
		if i < many:
			_try(s, g[0] + (i % int(g[2])) * g[1], g[3] + int(i / float(g[2])) * g[4])
			continue
		if job["best"].is_empty():
			stuck = "Kein Weg gefunden: %s" % goal_name(s)
			job = {}
			trip = {}
			_say(stuck, "Macht die Bahn erst rund.", true)
			return
		if i == many:
			job["fine"] = [g[1] * 0.5, g[4] * 0.5]
			job["turn"] = 0
			job["better"] = false
		var f: Array = job["fine"]
		var d: Array = [[1, 0], [-1, 0], [0, 1], [0, -1]][job["turn"]]
		var b: Array = job["best"]
		job["better"] = _try(s, b[1] + d[0] * f[0], b[2] + d[1] * f[1]) or job["better"]
		job["turn"] = (job["turn"] + 1) % 4
		if job["turn"] == 0:
			if not job["better"]:
				job["fine"] = [f[0] * 0.5, f[1] * 0.5]
			job["better"] = false
			if f[0] < 0.4 or job["i"] > many + 400:
				_found(s)
				return


## Prüft eine Abfahrt (Flugzeit) mit einer Dauer. Merkt sich den Weg, wenn er besser ist: [Preis, Abfahrt, Dauer]
func _try(s, start: float, takes: float) -> bool:
	if start < s.t + 20.0 or takes < 60.0:
		return false
	var mu: float = s.MU[s.body]
	var from := Orbits.coast(mu, job["from"], start - job["at"])
	var moon: bool = job["kind"] == "mond"
	var to: Array = s.body_state(MOND, s.epoch + start + takes) if moon else s.target_state(goal, s.epoch + start + takes)
	var w := Orbits.reach(mu, from, to, takes, _spin(from))
	if w.is_empty():
		return false
	var o := Orbits.shape(mu, [from[0], from[1], w[0], w[1]])
	if o["low"] < s.RADIUS[s.body] + (Bodies.atmo(s.body) + 800.0 if s.body == ERDE else 3000.0) or not moon and o["high"] > s.orbit_roof(s.body) + s.RADIUS[s.body]:
		return false
	var leave := Vector2(w[0] - from[2], w[1] - from[3]).length()
	var meet := Vector2(w[2] - to[2], w[3] - to[3]).length()
	if moon:
		var low: float = s.RADIUS[MOND] + MOON_ORBIT
		meet = sqrt(meet * meet + 2.0 * s.MU[MOND] / low) - sqrt(s.MU[MOND] / low)
	var price: float = leave + meet + (start - s.t + takes) * 0.002
	if not job["best"].is_empty() and price >= job["best"][0]:
		return false
	job["best"] = [price, start, takes]
	return true


func _found(s) -> void:
	var b: Array = job["best"]
	var mu: float = s.MU[s.body]
	var from := Orbits.coast(mu, job["from"], b[1] - job["at"])
	var moon: bool = job["kind"] == "mond"
	job = {}
	fixes = 0
	var when: float = b[1] + b[2]
	var to: Array = s.target_state(goal, s.epoch + when) if not moon else _beside_moon(s, from, b[1], when)
	var w := Orbits.reach(mu, from, to, b[2], _spin(from))
	if w.is_empty():
		forget()
		return
	trip = {"id": goal, "arrive": when, "to": to}
	_burn_at(s, "Kurs zum Mond" if moon else "Kurs zum Ziel", "Ankunft nach %s." % clock(b[2]), [w[0] - from[2], w[1] - from[3]], b[1], "ort", to, when)


## Anflug: das Tempo zum Ziel so führen, dass man kurz davor steht.
func _close_in(s, rel: Array) -> void:
	var d: float = rel[4]
	var a := maxf(s._full_accel(), 0.1)
	var stop := sqrt(2.0 * a * 0.55 * maxf(d - 700.0, 0.0))
	var there := Vector2(rel[0], rel[1]) / d
	var go := Vector2(rel[2], rel[3])
	var along := go.dot(there)
	var side := (go - there * along).length()
	if along < 0.0 and d > 60000.0 or d > 90000.0:
		forget()
		return
	var pass_by := side / maxf(along, 0.1) * d
	var cruise := clampf(d / 90.0, 8.0, 60.0)
	var want := there * minf(stop * 0.9, maxf(cruise, along if pass_by < 800.0 else 0.0))
	var gap := want - go
	# Solange der Kurs passt und noch Platz zum Bremsen ist, wird gewartet
	var fine: bool = along > minf(cruise * 0.6, stop * 0.5) and along < stop and pass_by < 1200.0
	if closing and gap.length() < 1.0 or fine and not closing:
		closing = false
		var brake := (d - 700.0 - along * along / (2.0 * a * 0.55)) / maxf(along, 0.1)
		aim = (-go).angle()
		event = ["Bremsen", s.t + brake - 6.0] if brake > 20.0 else []
		if mode == PLAN:
			_say("%d m/s abbremsen, bis zu 2 km vor dem Ziel" % int(go.length()), "Jetzt %.1f km entfernt." % (d / 1000.0))
		else:
			_say("Bremsen in %s: %d m/s" % [clock(maxf(brake, 0.0)), int(go.length())], "%s: %.1f km entfernt" % [goal_name(s), d / 1000.0])
		return
	closing = true
	aim = gap.angle()
	push = clampf(gap.length() / (a * 0.6), 0.02, 1.0) if absf(angle_difference(s.ang, aim)) < 0.12 else 0.0
	if mode == PLAN:
		_say("Tempo zum Ziel auf unter 15 m/s bringen", "Jetzt %.1f km entfernt, %d m/s." % [d / 1000.0, int(rel[5])])
	else:
		_say("JETZT VOLLGAS: noch %d m/s" % ceili(gap.length()) if gap.length() > a * 1.5 else "Wenig Schub: noch %.1f m/s" % gap.length(), "%s: %.1f km entfernt, %d m/s" % [goal_name(s), d / 1000.0, int(rel[5])], true)


# --- Zum Mond ------------------------------------------------------------------------

func _to_moon(s) -> void:
	if not trip.has("arrive"):
		job = {"kind": "mond", "i": 0, "best": [], "at": s.t, "from": _state(s), "grid": _grid(s, s.MOON_DIST, 0.62, 1.12)}
		_search(s)
		return
	var here := _state(s)
	var meet := _meet_moon(s, here, s.t, trip["arrive"] + 4000.0)
	var low := -INF
	if not meet.is_empty():
		low = Orbits.shape(s.MU[MOND], meet[1])["low"] - s.RADIUS[MOND]
	var ok: bool = low > (11000.0 if engaged else 9000.0) and low < (22000.0 if engaged else 40000.0)
	if not ok and fixes < 4 and trip["arrive"] - s.t > 500.0 and (meet.is_empty() or meet[0] - s.t > 200.0):
		fixes += 1
		var from := Orbits.coast(s.MU[ERDE], here, 20.0)
		var to := _beside_moon(s, from, s.t + 20.0, trip["arrive"])
		var w := Orbits.reach(s.MU[ERDE], from, to, trip["arrive"] - s.t - 20.0, _spin(here))
		if not w.is_empty() and Vector2(w[0] - from[2], w[1] - from[3]).length() < 80.0:
			_burn_at(s, "Kurs korrigieren", "Der Mond liegt sonst nicht richtig im Weg.", [w[0] - from[2], w[1] - from[3]], s.t + 20.0, "ort", to, trip["arrive"])
			return
	if meet.is_empty():
		forget()                        # der Kurs führt nicht zum Mond: neu suchen
		return
	aim = atan2(s.vy, s.vx)
	_wait(s, "Mondbereich", meet[0] + 1.0, "Ankunft am Mond in %s" % clock(meet[0] - s.t), "Der Kurs führt %d km über dem Boden vorbei." % int(low / 1000.0))


## Wann und wie das Schiff ohne Schub in den Bereich des Mondes kommt: [Flugzeit, Zustand vom Mond aus], [] wenn gar nicht.
func _meet_moon(s, from: Array, start: float, last: float) -> Array:
	var mu: float = s.MU[ERDE]
	var edge := Bodies.soi(MOND)
	var wait := Orbits.time_at(mu, from, s.MOON_DIST - edge)
	if wait == INF:
		return []
	if from[0] * from[0] + from[1] * from[1] > pow(s.MOON_DIST - edge, 2.0):
		wait = 0.0
	var a := start + wait
	var step_by := 90.0
	while a < last:
		if _moon_gap(s, from, start, a) < edge:
			break
		a += step_by
	if a >= last:
		return []
	var out := maxf(a - step_by, start)
	for i in 24:
		var mid := (out + a) * 0.5
		if _moon_gap(s, from, start, mid) < edge:
			a = mid
		else:
			out = mid
	return [a, _from_moon(s, Orbits.coast(mu, from, a - start), a)]


func _moon_gap(s, from: Array, start: float, time: float) -> float:
	var p := _from_moon(s, Orbits.coast(s.MU[ERDE], from, time - start), time)
	return sqrt(p[0] * p[0] + p[1] * p[1])


static func _from_moon(s, at: Array, time: float) -> Array:
	var m: Array = s.body_state(MOND, s.epoch + time)
	return [at[0] - m[0], at[1] - m[1], at[2] - m[2], at[3] - m[3]]


## Der Ort neben dem Mond, auf den man zielen muss, damit die Bahn MOON_ORBIT hoch am Mond vorbeiführt. Wer auf die Mitte zielt, stürzt ab.
func _beside_moon(s, from: Array, start: float, when: float) -> Array:
	var mu: float = s.MU[ERDE]
	var m: Array = s.body_state(MOND, s.epoch + when)
	var w := Orbits.reach(mu, from, m, when - start, _spin(from))
	if w.is_empty():
		return m
	var go := Vector2(w[2] - m[2], w[3] - m[3]).normalized()
	var want: float = s.RADIUS[MOND] + MOON_ORBIT
	var best: Array = []
	for side in [1.0, -1.0]:
		var near := 0.0
		var far := 120000.0
		var to: Array = m
		for i in 22:
			var mid := (near + far) * 0.5
			to = [m[0] - go.y * side * mid, m[1] + go.x * side * mid]
			var v := Orbits.reach(mu, from, to, when - start, _spin(from))
			var meet := _meet_moon(s, [from[0], from[1], v[0], v[1]], start, when + 4000.0) if not v.is_empty() else []
			# auf welcher Seite geht es vorbei, und wie tief?
			var o := Orbits.shape(s.MU[MOND], meet[1]) if not meet.is_empty() else {}
			if o.is_empty() or o["way"] == -side and o["low"] > want:
				far = mid
			else:
				near = mid
		var v := Orbits.reach(mu, from, to, when - start, _spin(from))
		if v.is_empty():
			continue
		var price := Vector2(v[0] - from[2], v[1] - from[3]).length()
		if best.is_empty() or price < best[0]:
			best = [price, to]
	return best[1] if not best.is_empty() else m


func _arrive_at_moon(s, o: Dictionary) -> void:
	var here := _state(s)
	var mu: float = s.MU[MOND]
	var ground: float = s.RADIUS[MOND]
	var wait := Orbits.time_to(mu, here, true)
	if wait == INF:                     # schon vorbei: hier abfangen, solange man noch nah ist
		_burn_at(s, "Am Mond abbremsen", "Sonst fliegt ihr am Mond vorbei.", _to_circle(mu, here), s.t + 3.0, "rund")
		return
	var low: float = o["low"] - ground
	if (low < 9000.0 or low > 45000.0) and wait > 90.0 and fixes < 4:
		fixes += 1
		var from := Orbits.coast(mu, here, 15.0)
		var side := _low_by_side(mu, from, ground + MOON_ORBIT)
		if not side.is_empty():
			_burn_at(s, "Kurs korrigieren", "Der Kurs trifft den Mond." if low < 0.0 else "Der Kurs führt sonst %d km über dem Boden vorbei." % int(low / 1000.0), side, s.t + 15.0)
			return
	_burn_at(s, "In die Mondumlaufbahn", "Ohne Bremsen fliegt ihr am Mond vorbei.", _to_circle(mu, Orbits.coast(mu, here, wait)), s.t + wait, "rund")


## Kleinster Schub quer zur Flugrichtung, nach dem der tiefste Punkt bei low liegt. [] wenn 120 m/s nicht reichen.
static func _low_by_side(mu: float, at: Array, low: float) -> Array:
	var v := sqrt(at[2] * at[2] + at[3] * at[3])
	var best: Array = []
	for side in [1.0, -1.0]:
		var nx: float = -at[3] / v * side
		var ny: float = at[2] / v * side
		var before: float = Orbits.shape(mu, at)["low"] - low
		for i in range(1, 41):
			var k := i * 3.0
			var now: float = Orbits.shape(mu, [at[0], at[1], at[2] + nx * k, at[3] + ny * k])["low"] - low
			if (now > 0.0) != (before > 0.0):
				var a := k - 3.0
				var b := k
				for j in 20:
					var mid := (a + b) * 0.5
					if (Orbits.shape(mu, [at[0], at[1], at[2] + nx * mid, at[3] + ny * mid])["low"] - low > 0.0) == (before > 0.0):
						a = mid
					else:
						b = mid
				if best.is_empty() or b < _len(best):
					best = [nx * b, ny * b]
				break
			before = now
	return best


# --- Mondlandung ---------------------------------------------------------------------

func _begin_landing(s) -> void:
	var here := _state(s)
	var mu: float = s.MU[MOND]
	var o := Orbits.shape(mu, here)
	var plan: Array = s.landing_burn()
	var mid := 25.0
	var dv := 0.0
	if plan.is_empty():
		# Kein Landeplatz: überall ist recht. Die Bahn trifft den Boden flach.
		var ra := sqrt(here[0] * here[0] + here[1] * here[1])
		var rp: float = s.RADIUS[MOND] - 5000.0
		dv = sqrt(mu / ra) - sqrt(2.0 * mu * rp / (ra * (ra + rp)))
	else:
		dv = plan[1]
		mid = plan[0] + burn_time(s, dv) * 0.5
		if mid < 15.0:
			mid += TAU / o["n"]
	if o["high"] - o["low"] > 12000.0 and fixes < 2:
		fixes += 1
		_round_off(s, "Mondumlaufbahn abrunden")
		return
	var from := Orbits.coast(mu, here, mid)
	var v := sqrt(from[2] * from[2] + from[3] * from[3])
	_burn_at(s, "Abstieg einleiten", "Danach führt die Bahn zum Landeplatz." if not plan.is_empty() else "Danach führt die Bahn zum Boden.", [-from[2] / v * dv, -from[3] / v * dv], s.t + mid)
	landing = true


## Meter bis zur Landestelle, nach rechts positiv wie site_gap().
func _spot_gap(s) -> float:
	var gap: float = s.site_gap()
	if gap != INF and absf(gap) < 60000.0:
		return gap
	if is_nan(spot):
		var here := _state(s)
		var fall := Orbits.time_at(s.MU[MOND], here, s.RADIUS[MOND])
		var p := Orbits.coast(s.MU[MOND], here, fall) if fall < INF else here
		spot = atan2(p[1], p[0])
	return angle_difference(atan2(s.y, s.x), spot) * s.RADIUS[MOND]


## Landung: Wunschtempo zur Seite und nach unten, so dass der Bremsweg immer reicht. Schub und Neigung folgen daraus.
func _descend(s) -> void:
	var up: float = s.up_angle()
	var d := _spot_gap(s)
	var most := maxf(s._full_accel(), 0.1)
	var g: float = s.local_gravity()
	var right: float = sin(up) * s.vx - cos(up) * s.vy
	var climb: float = s.vertical_speed()
	var high: float = s.altitude() if s.site == "hoehle" and absf(d) > 30.0 else s.clearance()
	var stop := maxf(most * 0.55, 0.6)
	var want_side := -signf(d) * sqrt(stop * maxf(absf(d) - 2.0, 0.0))
	if absf(d) < 12.0:
		want_side = -d * 0.25
	var stay := 0.0 if absf(d) < 10.0 and absf(right) < 2.5 else minf(45.0 + absf(d) * 0.12, 4000.0)
	var drop := high - stay
	var want_up := -minf(sqrt(2.0 * maxf(most - g, 0.1) * 0.35 * drop) + 1.2, 300.0) if drop > 0.0 else minf(-drop * 0.3, 8.0)
	if stay == 0.0 and not engaged:
		want_up = maxf(want_up, -maxf(1.5, high * 0.12))        # von Hand geht es gemächlicher hinunter
	if stay == 0.0 and high < 12.0:
		want_up = -1.5
	var ax := clampf((want_side - right) * 0.9, -most, most)
	# Seitlich nur bremsen, nie Anlauf nehmen, solange man schnell genug hinkommt
	if signf(ax) == signf(right) and absf(right) > minf(absf(want_side) * 0.4, 30.0):
		ax = 0.0
	var ay := clampf((want_up - climb) * 1.2 + g, 0.0, most)
	if s.clearance() < 5.0:
		ax = 0.0
	var tilt := clampf(atan2(ax, maxf(ay, 0.4)), -1.35, 1.35)
	var need := sqrt(ax * ax + ay * ay)
	if need < 0.05 * most:
		tilt = clampf(atan2(-right, maxf(-climb, 0.4)), -1.35, 1.35)
	aim = up - tilt
	push = clampf(need / most, 0.0, 1.0) if absf(angle_difference(s.ang, aim)) < 0.5 else 0.0
	event = []
	if need < 0.05 * most and high > 4000.0:
		var free := _free_fall(s, stop, most, g)
		if free > 15.0:
			event = ["Landeanflug", s.t + free - 8.0]
	var where := "Höhe %s, sinkt mit %.0f m/s, %s bis zum Platz" % [_far(s.clearance()), maxf(-climb, 0.0), _far(absf(d))]
	if s.delta_v() < 0.5:
		stuck = "Der Treibstoff ist leer"
		_say(stuck, where, true)
		if engaged:
			release(s)
	elif mode == PLAN:
		_say("Landen: über dem Platz unter 5 m/s, aufrecht", where)
	else:
		# Menschen brauchen ruhige Ansagen: grobe Stufen, und jede gilt eine Weile
		gas_for -= tick
		if gas_for <= 0.0 and absf(push - gas) > (0.03 if push < 0.4 else 0.09) or push > gas + 0.3 or push < gas - 0.3:
			gas = 0.0 if push < 0.04 else maxf(snappedf(push, 0.05 if push < 0.4 else 0.1), 0.05)
			gas_for = 0.8
		if gas <= 0.0:
			_say("Schub aus, fallen lassen" if event.is_empty() else "Bremsen in %s, bis dahin fallen lassen" % clock(event[1] + 8.0 - s.t), where)
		else:
			_say("Schub auf %d %%" % roundi(gas * 100.0), where, true)


## So viele Sekunden darf man noch fallen, bevor der Bremsweg knapp wird.
func _free_fall(s, stop: float, most: float, g: float) -> float:
	var here := _state(s)
	var time := 0.0
	while time < 900.0:
		var p := Orbits.coast(s.MU[MOND], here, time + 5.0)
		var r := sqrt(p[0] * p[0] + p[1] * p[1])
		var high: float = r - s.RADIUS[MOND]
		var d: float = angle_difference(atan2(p[1], p[0]), spot if not is_nan(spot) else _site_angle(s)) * s.RADIUS[MOND]
		var right: float = (p[1] * p[2] - p[0] * p[3]) / r
		var sink: float = -(p[0] * p[2] + p[1] * p[3]) / r
		if high < 3500.0 or right * right > stop * maxf(absf(d), 1.0) * 0.8 or sink * sink > 2.0 * (most - g) * 0.3 * high:
			break
		time += 5.0
	return time


func _site_angle(s) -> float:
	return atan2(s.y, s.x) + s.site_gap() / s.RADIUS[MOND]


# --- Heim ----------------------------------------------------------------------------

## Vom Mond weg, so dass die Bahn in der Lufthülle der Erde endet.
func _leave_moon(s, o: Dictionary) -> void:
	if o["a"] < 0.0 or o["high"] > Bodies.soi(MOND) * 0.8:
		var here := _state(s)
		var out := Orbits.time_at(s.MU[MOND], here, Bodies.soi(MOND) * 1.005)
		if out < INF:
			aim = atan2(s.vy, s.vx)
			_wait(s, "Mondbereich verlassen", s.t + out + 2.0, "Heimweg: noch %s im Mondbereich" % clock(out), "Danach geht es zur Erde.")
			return
	if is_nan(entry):
		entry = _best_entry(s, sqrt(2.0 * s.MU[ERDE] / (s.RADIUS[ERDE] + s.ATMO)) * 0.96)
	job = {"kind": "heim", "i": 0, "best": [], "at": s.t, "from": _state(s), "round": TAU / o["n"]}
	_search(s)


## Für jede Abfahrt in der nächsten Runde das kleinste Tempo, das zur Erde führt.
func _search_home(s) -> void:
	var mu: float = s.MU[MOND]
	for k in 3:
		var i: int = job["i"]
		job["i"] += 1
		if i >= 72:
			break
		var start: float = job["at"] + 30.0 + job["round"] * i / 72.0
		var from := Orbits.coast(mu, job["from"], start - job["at"])
		var v := sqrt(from[2] * from[2] + from[3] * from[3])
		var r := sqrt(from[0] * from[0] + from[1] * from[1])
		var free := sqrt(2.0 * mu / r) - v
		var before := NAN
		for j in 14:
			var dv := free + 1.0 + j * 9.0
			var now := _earth_low(s, from, start, dv / v)
			if not is_nan(before) and before > 0.0 and now <= 0.0:
				var a := dv - 9.0
				var b := dv
				for n in 16:
					var mid := (a + b) * 0.5
					if _earth_low(s, from, start, mid / v) > 0.0:
						a = mid
					else:
						b = mid
				if job["best"].is_empty() or b < job["best"][0]:
					job["best"] = [b, start]
				break
			before = now
	if job["i"] < 72:
		return
	var best: Array = job["best"]
	var from_there: Array = job["from"]
	var at: float = job["at"]
	job = {}
	if best.is_empty():
		_round_off(s, "Mondumlaufbahn abrunden")
		return
	var p := Orbits.coast(mu, from_there, best[1] - at)
	var fast := sqrt(p[2] * p[2] + p[3] * p[3])
	fixes = 0
	_burn_at(s, "Heimflug", "Danach fallt ihr zur Erde.", [p[2] / fast * best[0], p[3] / fast * best[0]], best[1])


## So viele Meter liegt der tiefste Punkt der Bahn um die Erde über dem gewünschten, wenn das Schiff hier um den Anteil more schneller wird.
func _earth_low(s, from: Array, start: float, more: float) -> float:
	var at := [from[0], from[1], from[2] * (1.0 + more), from[3] * (1.0 + more)]
	var out := Orbits.time_at(s.MU[MOND], at, Bodies.soi(MOND) * 1.005)
	if out == INF:
		return NAN
	var p := Orbits.coast(s.MU[MOND], at, out)
	var m: Array = s.body_state(MOND, s.epoch + start + out)
	return Orbits.shape(s.MU[ERDE], [p[0] + m[0], p[1] + m[1], p[2] + m[2], p[3] + m[3]])["low"] - s.RADIUS[ERDE] - entry


## Tiefster Punkt der Heimkehrbahn mit der geringsten Hitze. fast ist das Tempo am Rand der Luft.
func _best_entry(s, fast: float) -> float:
	var best := [INF, 6000.0]
	var mu: float = s.MU[ERDE]
	var edge: float = s.RADIUS[ERDE] + s.ATMO - 1.0
	for low in [0.0, 3000.0, 6000.0, 9000.0]:
		var rp: float = s.RADIUS[ERDE] + low
		var energy := fast * fast * 0.5 - mu / edge
		var h := rp * sqrt(2.0 * (energy + mu / rp))
		var flat := h / edge
		if flat >= fast:
			continue
		var fall: Array = s._fall(ERDE, 0.0, edge, flat, -sqrt(fast * fast - flat * flat), 0.0, Parts.seg_mass(s.segs[0]))
		if fall[2] and fall[1] < best[0] - 0.01:
			best = [fall[1], low]
	return best[1]


func _home(s, o: Dictionary) -> void:
	var here := _state(s)
	var mu: float = s.MU[ERDE]
	var ground: float = s.RADIUS[ERDE]
	if is_nan(entry):
		var edge: float = ground + s.ATMO
		var v2: float = here[2] * here[2] + here[3] * here[3] + 2.0 * mu * (1.0 / edge - 1.0 / s.radius())
		entry = _best_entry(s, sqrt(maxf(v2, 10000.0)))
	var low: float = o["low"] - ground
	var falls: bool = low < s.ATMO - 6000.0
	if s.in_atmosphere() or falls and Orbits.time_at(mu, here, ground + s.ATMO) < 60.0:
		_come_down(s)
		return
	var from_far: bool = o["high"] > ground + 500000.0
	if absf(low - entry) < (1500.0 if engaged else 2500.0) or falls and not from_far and low < entry or fixes >= 5:
		if falls:
			_come_down(s)
			return
	fixes += 1
	# Hoch oben kostet es am wenigsten, den tiefsten Punkt zu verschieben
	var wait := 20.0
	if not from_far and o["e"] > 0.03 or from_far and s.vertical_speed() > 0.0 and o["a"] > 0.0:
		wait = maxf(Orbits.time_to(mu, here, false), 5.0)
	var from := Orbits.coast(mu, here, wait)
	var r := sqrt(from[0] * from[0] + from[1] * from[1])
	var tx: float = -from[1] / r * _spin(from)
	var ty: float = from[0] / r * _spin(from)
	var a := -sqrt(from[2] * from[2] + from[3] * from[3])
	var b := 200.0
	for i in 40:
		var mid := (a + b) * 0.5
		if Orbits.shape(mu, [from[0], from[1], from[2] + tx * mid, from[3] + ty * mid])["low"] > ground + entry:
			b = mid
		else:
			a = mid
	_burn_at(s, "Heimweg einstellen" if from_far else "Bremsen zum Heimflug", "Danach führt die Bahn in die Luft der Erde.", [tx * b, ty * b], s.t + wait)


## Der letzte Teil: Ballast weg, Schirm scharf, den Rest macht die Luft.
func _come_down(s) -> void:
	aim = NAN if s.in_atmosphere() else atan2(-s.vy, -s.vx)
	event = []
	var top: Dictionary = s.segs[0]
	if not top["chute"]:
		_say("Kein Fallschirm an Bord", "So kommt niemand heil herunter.", true)
		return
	var here := _state(s)
	var edge: float = Orbits.time_at(s.MU[ERDE], here, s.RADIUS[ERDE] + s.ATMO) if not s.in_atmosphere() else 0.0
	if burn.is_empty() and s.segs.size() == 1 and not s.chute_armed and s.delta_v() > 5.0:
		if s.in_atmosphere():
			if _burn_off(s):
				return
		elif edge < 200.0 and not trip.get("braked", false):
			var dv := _brake_before(s, here, edge)
			trip["braked"] = true
			if dv > 5.0:
				var at := Orbits.coast(s.MU[ERDE], here, maxf(edge - 15.0, 0.0))
				var v := sqrt(at[2] * at[2] + at[3] * at[3])
				_burn_at(s, "Vor dem Eintritt bremsen", "Sonst ist die Kapsel zu schwer oder zu schnell für die Luft.", [-at[2] / v * dv, -at[3] / v * dv], s.t + maxf(edge - 15.0 - burn_time(s, dv) * 0.5, 3.0))
				return
	if edge > (190.0 if s.segs.size() == 1 else 200.0) and edge < INF:
		_wait(s, "Atmosphäre", s.t + edge - 180.0, "Eintritt in die Luft in %s" % clock(edge), "Vorher noch Ballast abwerfen und den Schirm scharf machen.")
		return
	if s.segs.size() > 1:
		_say("Ballast abwerfen", "Stufentaste, bis nur noch die Kapsel übrig ist.", true)
		if engaged and stage_wait <= 0.0:
			s.throttle = 0.0
			s.next_stage()
			s.throttle = 0.0
			stage_wait = 0.6
		return
	if s.delta_v() > 5.0 and not s.chute_armed and not _lands_soft(s):
		_say("Zu schwer für den Schirm", "In der Luft verbrennt ihr gleich den übrigen Treibstoff.")
		return
	if not s.chute_armed:
		_say("Schirm scharf machen", "Stufentaste. Er öffnet von selbst, sobald ihr langsam genug seid.", true)
		if engaged and stage_wait <= 0.0:
			s.next_stage()
		return
	_say("Alles bereit: Der Schirm bringt euch herunter", "Nicht lenken, die Rakete dreht sich von selbst richtig.")
	if engaged and s.hands_off():
		s.finish()


## So viele m/s vor dem Eintritt bremsen, damit Hitze und Gewicht der Kapsel passen. 0, wenn es so geht.
func _brake_before(s, here: Array, edge: float) -> float:
	var at := Orbits.coast(s.MU[ERDE], here, maxf(edge, 0.0))
	var v := sqrt(at[2] * at[2] + at[3] * at[3])
	var out := Parts.engine_output(s.bottom(), s.levels, 0.0)
	var ve: float = out[0] / maxf(out[1], 0.0001)
	var m := Parts.total_mass(s.segs)
	var best := [INF, 0.0]
	for i in 11:
		var dv: float = minf(s.delta_v(), v * 0.85) * i / 10.0
		var k := 1.0 - dv / v
		var after := m * exp(-dv / ve)
		var fall: Array = s._fall(ERDE, at[0], at[1], at[2] * k, at[3] * k, 0.0, after)
		var cost: float = maxf(fall[1] - 0.6, 0.0) * 10.0 + dv * 0.0002 + (5.0 if fall[2] == INF or fall[2] > SOFT and s.delta_v() - dv < 600.0 else 0.0)
		if cost < best[0]:
			best = [cost, dv]
	return best[1]


## Zu schwer für den Schirm? Dann im Sinkflug so viel Treibstoff verbrennen, bis er die Kapsel trägt.
func _burn_off(s) -> bool:
	# Erst so tief zünden, wie es der Bremsweg erlaubt: In der dichten Luft unten bremst sie selbst am besten mit
	var top := minf(5000.0 + s.speed() * burn_time(s, s.delta_v()) * 0.6, 14000.0 if s.delta_v() < 400.0 else 19000.0)
	if s.vertical_speed() > 0.0 or s.altitude() > top and not trip.get("burning", false) or _lands_soft(s):
		return false
	trip["burning"] = true
	var falls: float = -s.vertical_speed()
	aim = atan2(-s.vy, -s.vx) if s.speed() > 120.0 else lerp_angle(s.up_angle(), atan2(-s.vy, -s.vx), 0.5)
	var a := maxf(s._full_accel(), 0.1)
	# Oben zügig, unten schwebt er, bis die Kapsel leicht genug ist: Der Schirm braucht noch Höhe zum Öffnen
	var sink := clampf((s.altitude() - 1500.0) * 0.03, 0.0, 100.0)
	push = clampf((s.local_gravity() + (falls - sink) * 0.5) / a, 0.0, 1.0) if absf(angle_difference(s.ang, aim)) < 0.5 else 0.0
	_say("Treibstoff verbrennen: Schub gegen die Flugrichtung", "Die Kapsel ist noch zu schwer oder zu schnell für den Schirm.", true)
	return true


## Trägt der Schirm das Schiff, so wie es jetzt fällt, sanft genug zum Boden?
func _lands_soft(s) -> bool:
	if s.t > soft_at or soft_at > s.t + 1.0:
		soft_at = s.t + 0.5
		soft = s._fall(ERDE, s.x, s.y, s.vx, s.vy, s.heat)[2] < SOFT
	return soft


# --- Andocken ------------------------------------------------------------------------

## Die letzten Meter mit einem Modul: außen herum, gerade ausrichten, langsam hinein. Er benutzt nur, was auch Spieler haben.
func _dock(s) -> void:
	var d = s.docking
	event = []
	aim = NAN
	if d == null:
		return
	var r: Dictionary = d.reading()
	var out: Vector2 = d.normal.rotated(d.turn)
	var here := Vector2(d.x, d.y)
	var half: float = d.length * 0.5
	var lined: bool = absf(r["off"]) < 0.7 and absf(r["tilt"]) < 6.0
	var last: Vector2 = d.port_now() + out * (half + (0.3 if lined else 9.0))
	var round_it := angle_difference(here.angle(), last.angle())
	var wide: float = d.boxes.reduce(func(far: float, b: Vector2) -> float: return maxf(far, b.length() + half + 6.0), 45.0)
	var around := absf(round_it) > 0.6
	if around:
		last = Vector2.from_angle(here.angle() + signf(round_it) * 0.5) * wide
	var gap := last - here
	var most := 0.7 if lined else clampf(gap.length() * 0.12, 0.5, 4.0)
	var turning := Vector2(-d.spin * here.y, d.spin * here.x)
	var want := gap.limit_length(1.0) * minf(most, gap.length() * 0.35) + turning
	var missing := want - Vector2(d.vx, d.vy)
	if mode == PLAN:
		_say("Andocken: höchstens 1 m/s und 10° schief", "Abstand %.0f m, Tempo %.1f m/s" % [r["far"], r["speed"]])
	elif around:
		_say("Außen herum zum Andockplatz", "Abstand %.0f m, Tempo %.1f m/s" % [r["far"], r["speed"]])
	elif not lined:
		_say("Ausrichten: %.1f m zur Seite, %d° schief" % [absf(r["off"]), absi(roundi(r["tilt"]))], "Abstand %.0f m, Tempo %.1f m/s" % [r["far"], r["speed"]])
	else:
		_say("Gerade hinein, langsamer als 1 m/s", "Abstand %.0f m, Tempo %.1f m/s" % [r["far"], r["speed"]], r["speed"] > 0.9)
	if not engaged:
		return
	var nose := Vector2.from_angle(d.ang)
	s.throttle_input = clampf(missing.dot(nose) * 4.0, -1.0, 1.0)
	s.strafe = absf(r["tilt"]) < 3.0 and absf(d.om - d.spin) < 0.05
	s.turn_input = clampf(missing.dot(nose.orthogonal()) * 4.0, -1.0, 1.0) if s.strafe else clampf(deg_to_rad(r["tilt"]) * 1.5 + (d.om - d.spin) * 2.5, -1.0, 1.0)


# --- Der Autopilot -------------------------------------------------------------------

## Setzt um, was der Plan sagt: Schub, Stufen, Vorspulen.
func _fly(s) -> void:
	if done:
		engaged = false
		s.throttle = 0.0
		s.sas = 0
		return
	if s.grounded and s.at_home():
		return                          # Zünden ist das Startzeichen der Spieler
	s.throttle = push
	if push > 0.0 and s.ignited and stage_wait <= 0.0:
		if s.stalled:
			s.next_stage()
			stage_wait = 0.5
		elif Parts.seg_fuel(s.bottom()) <= 0.0 and s.segs.size() > 1 and s.bottom()["booster_fuel"] <= 0.0 and _fuel_above(s):
			s.next_stage()
			s.throttle = push
			stage_wait = 0.5
	if push <= 0.0 and not event.is_empty() and event[1] - s.t > 8.0 and s.can_warp():
		s.skip_until(event[1])


func _fuel_above(s) -> bool:
	return s.segs.slice(0, -1).any(func(seg: Dictionary) -> bool: return seg["fuel"] > 0.0 and not seg["engines"].is_empty())


# --- Kleinigkeiten -------------------------------------------------------------------

func _wait(s, title: String, until: float, text: String, more: String) -> void:
	event = [title, until] if until > s.t + 1.0 else []
	_say(text, more)


func _say(text: String, more: String, urgent := false) -> void:
	tell = [text, more, urgent]


static func _state(s) -> Array:
	return [s.x, s.y, s.vx, s.vy]


static func _spin(at: Array) -> float:
	return -1.0 if at[0] * at[3] - at[1] * at[2] <= 0.0 else 1.0


static func _len(v: Array) -> float:
	return sqrt(v[0] * v[0] + v[1] * v[1])


static func _cap(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


## Minuten und Sekunden, ab einer Stunde mit Stunden.
static func clock(secs: float) -> String:
	var n := maxi(0, int(secs))
	return "%d:%02d:%02d" % [n / 3600, n / 60 % 60, n % 60] if n >= 3600 else "%d:%02d" % [n / 60, n % 60]


static func _far(m: float) -> String:
	return "%.1f km" % (m / 1000.0) if m >= 1000.0 else "%d m" % int(m)


## Die Richtung der Brennphase in Worten, bezogen auf die Flugrichtung zu dieser Zeit.
func _way(s, gap: Array, mid: float) -> String:
	var p := Orbits.coast(s.MU[s.body], _state(s), maxf(mid - s.t, 0.0))
	var off := angle_difference(atan2(p[3], p[2]), atan2(gap[1], gap[0]))
	var deg := roundi(rad_to_deg(absf(off)))
	# Links oder rechts der Flugrichtung: Was zeigt vom Himmelskörper weg?
	var above: bool = p[0] * gap[0] + p[1] * gap[1] > 0.0
	if deg <= 4:
		return "in Flugrichtung"
	if deg >= 176:
		return "gegen die Flugrichtung"
	if deg > 90:
		return "gegen die Flugrichtung, %d° nach %s" % [180 - deg, "oben" if above else "unten"]
	return "in Flugrichtung, %d° nach %s" % [deg, "oben" if above else "unten"]
