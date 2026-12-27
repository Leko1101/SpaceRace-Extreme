extends "res://scripts/challenges/challenge.gd"
## Einen taumelnden Asteroiden greifen und nach Hause bremsen: hinfliegen, mit seiner Drehung mitziehen und die Nase sanft aufsetzen,
## dann halten die Klammern. Vorwärts zündet das Triebwerk, und das Schiff schiebt ihn vor sich her bis auf die Höhe der Werft.
## Gerechnet werden die letzten Meter ganz unten in Flight, das Schieben in Load. Welche Asteroiden es gibt, weiß projects/shipyard.gd.
##
## Größere drehen schneller, sind krummer und ziehen weiter draußen vorbei. Loslassen geht immer: rückwärts, solange nur die Klammern
## sitzen, danach mit let_go(). Der Asteroid kreist dann dort weiter, wohin ihn der Schub gebracht hat.
##
## Zu zweit geht das Greifen leichter: Beim Anflug wirft die zweite Person einen Anker mit Seil auf den Rand und holt es ein, siehe assist().
## Das Seil führt das Schiff mit der Drehung mit. Allein geht es genauso, nur ohne Seil.
##
## Merker am Schiff: asteroid (Kennung aus asteroids(), solange die Klammern halten).
## Ereignisse: asteroid_near (Anflug beginnt), asteroid_taken (die andere Person ist schon dran), asteroid_bump, asteroid_again (zu weit weg),
## asteroid_grabbed, asteroid_off, asteroid_tow (das Schieben beginnt), asteroid_home (die Werft hat ihn), asteroid_moved (unterwegs
## losgelassen), asteroid_anchor (der Anker sitzt), asteroid_miss, asteroid_free (Anker gelöst), asteroid_burned (in die Luft geraten), asteroid_gone (aus dem Bereich der Erde geflogen).

const Parts = preload("res://scripts/parts.gd")
const Shipyard = preload("res://scripts/projects/shipyard.gd")

const READY := true
## Die Kennung eines Ziels ist GOAL und die Größe aus ASTEROIDS der Raumwerft.
const GOAL := "asteroid_"
## Die Namen sind kurz, weil sie im Flug in eine schmale Spalte müssen.
const GOALS := {
	"asteroid_klein": {"name": "Asteroid S", "r": 232000.0, "start": 2.6},
	"asteroid_gross": {"name": "Asteroid L", "r": 250000.0, "start": -2.2},
	"asteroid_selten": {"name": "Asteroid Erz", "r": 268000.0, "start": 1.4},
}
const AWAY := 4000.0                # erst so weit weg beginnt ein neuer Anflug, in Metern
const PUSH_OFF := 0.8               # so schnell stößt sich das Schiff beim Loslassen ab, in m/s
const HOME := "shipyard"            # auf die Höhe dieses Ziels muss der Asteroid
const NEAR := 8000.0                # um so viel darf seine Bahn dort überall abweichen, den Rest machen die Schlepper der Werft
const CALM := 2.0                   # langsamer dreht sich nichts, was die Ansage noch stört, in Grad je Sekunde

const ROLE := {"id": "anker", "name": "Anker setzen", "text": "Wirf den Anker auf den Asteroiden und hol das Seil ein. Es zieht das Schiff mit der Drehung mit.",
	"keys": [["turn", "zielen"], ["payload", "werfen, lösen"], ["thr", "Seil einholen, nachlassen"]]}

var joint = null
var pilot := 0
var yard = null                     # projects/shipyard.gd, null solange es keine Werft gibt
var rocks := {}                     # Ziel -> Rock, was diese Woche zu holen ist

var flight: Flight = null           # läuft, solange ein Schiff am Asteroiden ist
var at := ""                        # das Ziel, um das es dabei geht
var view_up := 0.0                  # dabei bleibt das Bild stehen, sonst wandert die Lenkung unter der Hand
var resting := ""                   # an diesem Ziel ist gerade nichts zu tun, bis das Schiff weg war

var load: Load = null               # läuft, solange das Schiff den Asteroiden schiebt
var real := true                    # im Simulator lässt sich alles üben, gebucht wird nichts
var brought: Array = []             # Kennungen, die dieser Flug zur Werft gebracht hat
var moved := {}                     # Kennung -> neue Bahn [Radius, Winkel zur Weltzeit 0], [] = verloren. Gebucht wird in result()


func begin(s, view) -> void:
	yard = view.camp.team.projects["shipyard"]
	joint = view.joint
	pilot = view.player
	real = not view.simulation
	for a in yard.asteroids(view.camp):
		var id: String = GOAL + a["size"]
		rocks[id] = Rock.new(a)
		s.targets.append(id)
		# Der andere ist gerade bei ihm und hat ihn vielleicht schon verschoben. Gebucht wird das erst nach der Landung
		if view.camp.claimed_by(a["id"]) >= 0 and s.TARGETS.has(id):
			continue
		var path: Array = yard.drift.get(a["id"], [GOALS[id]["r"], GOALS[id]["start"]])
		s.TARGETS[id] = GOALS[id].merged({"r": path[0], "start": path[1]}, true)


# --- Ankommen ----------------------------------------------------------------------

func wants(_s, id: String) -> bool:
	return rocks.has(id) and id != resting and load == null


## Beim Schieben schweigt der Dockrechner ganz: Zur Werft hin zählt nur die Höhe.
func quiet(_s, id: String) -> bool:
	return load != null or id != "" and id == resting


## Wer zuerst da ist, hat den Asteroiden bis zur Landung für sich.
func arrive(s, id: String) -> bool:
	if not wants(s, id):
		return false
	if s.claim.is_valid() and not s.claim.call(rocks[id].id):
		resting = id
		s.events.append("asteroid_taken")
		return true
	at = id
	_approach(s)
	return true


func take_over(s, to: Flight) -> void:
	flight = to
	if to != null:
		s.busy = self
	elif s.busy == self:
		s.busy = null
		_part("Der Anflug ist vorbei.")


## Die Aufgabe am Anker ist zu Ende. Beim nächsten Anflug darf sie wieder rufen.
func _part(why: String) -> void:
	if joint != null and joint.owner == self:
		joint.end(why, true)


## Bis hierher bringt der Autopilot das Schiff heran, die letzten Meter gehen von Hand.
func _approach(s) -> void:
	var rel: Array = s.target_relative(at)
	s.t += rel[4] / 20.0
	s.throttle = 0.0
	view_up = s.up_angle()
	take_over(s, Flight.new(rocks[at], Parts.total_height(s.segs), atan2(-rel[1], -rel[0]), rel[5], s.now()))
	s.events.append("asteroid_near")
	_follow(s)


## Setzt das Schiff dorthin, wo es relativ zum Asteroiden gerade ist.
func _follow(s) -> void:
	var here: Array = s.target_state(at, s.now())
	var half := flight.length * 0.5
	s.ang = flight.ang
	s.x = here[0] + flight.x - cos(s.ang) * half
	s.y = here[1] + flight.y - sin(s.ang) * half
	s.vx = here[2] + flight.vx
	s.vy = here[3] + flight.vy
	s.om = 0.0


func up(_s) -> float:
	return view_up


# --- Am Asteroiden --------------------------------------------------------------------

func step(s, dt: float) -> void:
	if flight.docked:
		_hold(s, dt)
		return
	if joint != null:
		joint.offer(pilot, self, s, ROLE)
	if flight.anchored and (joint == null or not joint.helping(pilot)):
		flight.anchored = false             # ohne die zweite Person hält niemand das Seil
	flight.step(dt, s.throttle_input, s.turn_input if s.strafe else 0.0, 0.0 if s.strafe else s.turn_input)
	s.felt_g = lerpf(s.felt_g, absf(s.throttle_input) * Flight.PUSH / 9.81, minf(1.0, dt * 4.0))
	_follow(s)
	s.events.append_array(flight.events.map(func(e: String) -> String: return "asteroid_" + e))
	flight.events.clear()
	if flight.crashed:
		s.impact_speed = flight.hit
		s.outcome = "crash"
		_part("Das Schiff ist am Asteroiden zerschellt.")
	elif flight.docked:
		s.flags["asteroid"] = flight.uid
		s.events.append("asteroid_grabbed")
		_part("Die Klammern halten. Gut gemacht!")


## Die zweite Person am Anker: zielen, werfen, Seil einholen.
func assist(_s, hand: Dictionary, dt: float) -> void:
	if flight != null and not flight.docked and not flight.crashed:
		flight.crew(dt, hand["turn"], hand["thrust"], hand["payload"])


## Die Klammern halten, das Schiff taumelt mit. Rückwärts lässt los, vorwärts beginnt das Schieben. Wer beim Aufsetzen noch eine Taste
## hält, löst damit nichts aus.
func _hold(s, dt: float) -> void:
	flight.rest(dt)
	_follow(s)
	s.felt_g = lerpf(s.felt_g, 0.0, minf(1.0, dt * 4.0))
	if absf(s.throttle_input) < 0.5:
		flight.free = true
	elif flight.free and s.throttle_input < 0.0:
		_push_off(s)
		take_over(s, null)
		s.events.append("asteroid_off")
	elif flight.free:
		_tow(s)


func _push_off(s) -> void:
	s.vx -= cos(s.ang) * PUSH_OFF
	s.vy -= sin(s.ang) * PUSH_OFF
	s.flags.erase("asteroid")
	resting = at


# --- Nach Hause schieben ----------------------------------------------------------------

## Das Triebwerk übernimmt. Von hier an fliegen Schiff und Asteroid als ein Körper auf ihrer Bahn, und die schwere Seite zieht zur Seite.
func _tow(s) -> void:
	var tip := flight.tip()
	load = Load.new(flight.rock, (-tip).rotated(-flight.ang), angle_difference(flight.ang, flight.turn))
	var here: Array = s.target_state(at, s.now())
	s.vx = here[2]
	s.vy = here[3]
	s.throttle = 0.0
	s.sas = 0
	s.om = load.rate
	s.segs[0]["dry"] += load.rock.mass
	s.targets.erase(at)
	s.target = HOME if HOME in s.targets else "mond"
	take_over(s, null)
	s.events.append("asteroid_tow")


## Die Lage rechnet Load, die Hilfen des Schiffs kommen gegen den Brocken nicht an. Der Wert ist nie genau 0, sonst lenkten sie mit.
func steer(s, turn: float) -> float:
	if load == null:
		return turn
	if load.wait:
		load.wait = s.throttle_input > 0.5      # der Druck, mit dem es losgeht, ist noch kein Vollgas
		s.throttle = 0.0
	s.sas = 0
	load.hand = turn
	return -(load.rate if load.rate != 0.0 else 0.000001) / 1.1


func push(s, dt: float) -> Vector2:
	if load == null:
		return Vector2.ZERO
	# Gedreht wird um den gemeinsamen Schwerpunkt, nicht um das Heck des Schiffs. Im Zeitraffer ruht die Drehung nur.
	var mid := load.middle(s) + Vector2(load.long(s), 0.0)
	var shift := mid.rotated(s.ang - s.om * dt) - mid.rotated(s.ang)
	s.x += shift.x
	s.y += shift.y
	if not s.coasting:
		load.turn(s, dt)
	return Vector2.ZERO


## Bahn, auf der die Werft ihn holt: [niedrigste, höchste Höhe] in Metern.
static func band(s) -> Array:
	var h: float = s.TARGETS[HOME]["r"] - s.RADIUS[s.ERDE]
	return [h - NEAR, h + NEAR]


## Was als Nächstes hilft: way 1 = in Flugrichtung schieben, -1 = dagegen, 0 = Schub aus. until ist die Höhe, bis zu der, what der Punkt
## der Bahn, um den es geht. now heißt, dass hier die richtige Stelle ist, sonst kommt sie am Punkt at.
func next_push(s) -> Dictionary:
	var o: Array = s.orbit()
	var room := band(s)
	var mid: float = (room[0] + room[1]) * 0.5
	if o[1] < room[0]:
		return {"way": 1.0, "what": "Periapsis", "until": mid, "at": "Apoapsis", "now": o[0] - s.altitude() < maxf((o[0] - o[1]) * 0.15, 3000.0)}
	if o[1] > room[1]:
		return {"way": -1.0, "what": "Periapsis", "until": mid, "at": "Apoapsis", "now": true}
	if o[0] > room[1]:
		return {"way": -1.0, "what": "Apoapsis", "until": mid, "at": "Periapsis", "now": s.altitude() - o[1] < maxf((o[0] - o[1]) * 0.15, 3000.0)}
	return {"way": 0.0, "what": "", "until": mid, "at": "", "now": true}


## So weit zeigt die Nase neben die Richtung, in die geschoben werden muss, in Grad. 0, wenn gerade nichts zu schieben ist.
func aside(s) -> float:
	var way: float = next_push(s)["way"]
	return rad_to_deg(angle_difference(atan2(s.vy * way, s.vx * way), s.ang)) if way != 0.0 else 0.0


## Der Rechner sagt an, was zu tun ist. Lenken und Schub geben müsst ihr selbst.
func plan(s) -> Array:
	return advice(s) if load != null and s.outcome == "" else []


func advice(s) -> Array:
	var next := next_push(s)
	var turning := rad_to_deg(load.rate)
	if next["way"] == 0.0:
		return ["Schub aus, die Schlepper der Werft übernehmen", "Die Bahn liegt auf der Höhe der Werft", true]
	if s.thrust_now > 0.0 and load.overpowered(s):
		return ["Weniger Schub!", "Die schwere Seite zieht stärker, als ihr gegenlenken könnt", true]
	if s.thrust_now <= 0.0 and absf(turning) > CALM:
		return ["Erst die Drehung anhalten", "Lenk kurz nach rechts" if turning > 0.0 else "Lenk kurz nach links", true]
	var way := "In Flugrichtung schieben" if next["way"] > 0.0 else "Gegen die Flugrichtung schieben"
	if not next["now"]:
		return ["Schub aus, bis zur %s vorspulen" % next["at"], "Dort geht es weiter: %s" % way, s.thrust_now > 0.0]
	return [way, "Bis die %s bei %d km liegt" % [next["what"], roundi(next["until"] / 1000.0)], true]


## Beim Schieben zählen nur die beiden Punkte der Bahn, nicht das Startfenster zu einem Ziel. [Name, Sekunden bis dahin] oder [].
func next_stop(s) -> Array:
	var best: Array = []
	for e in s.event_list:
		if e[0] in ["Periapsis", "Apoapsis", "Atmosphäre"] and e[1] - s.t > 6.0 and (best.is_empty() or e[1] - s.t < best[1]):
			best = [e[0], e[1] - s.t]
	return best


## Spult dorthin vor. Die Drehung ruht so lange und geht danach weiter.
func skip(s) -> bool:
	if load == null or not s.can_warp():
		return false
	s.predict()
	var stop := next_stop(s)
	if stop.is_empty():
		return false
	s.throttle = 0.0
	s.skip_left = stop[1]
	s.skip_rate = maxf(4.0, s.skip_left / s.SKIP_SECONDS)
	return true


## Die Klammern gehen mitten im Flug auf. Der Asteroid behält, was der Schub bis hierher erreicht hat, siehe _leave().
func let_go(s) -> void:
	if load == null:
		return
	var pushed := load.pushed
	var kept := _leave(s)
	_push_off(s)
	if not kept:
		s.events.append("asteroid_burned")
		return
	s.targets.append(at)
	s.target = at
	s.events.append("asteroid_moved" if pushed and real else "asteroid_off")


## Er kreist auf der Höhe weiter, die seine Bahn im Mittel hat, und beginnt dort, wo er gerade ist. So merkt sie sich mit zwei Zahlen.
## Reicht sie in die Luft oder bis zum Mond, ist er verloren: false.
func _leave(s) -> bool:
	var o: Array = s.orbit()
	if o[1] < s.ATMO or o[0] > s.orbit_roof(s.ERDE):
		_finish(s, "")
		return false
	if load.pushed:
		var r: float = (o[0] + o[1]) * 0.5 + s.RADIUS[s.ERDE]
		_move(s, [r, fposmod(atan2(s.y, s.x) + sqrt(s.MU[s.ERDE] / (r * r * r)) * s.now(), TAU)])
	_unload(s)
	return true


func _move(s, path: Array) -> void:
	if not real:
		return
	moved[load.rock.id] = path
	if not path.is_empty():
		s.TARGETS[at] = GOALS[at].merged({"r": path[0], "start": path[1]}, true)


func _unload(s) -> void:
	s.segs[0]["dry"] -= load.rock.mass
	s.flags.erase("asteroid")
	s.throttle = 0.0
	load = null


## Die Werft hat ihn, oder er ist verloren. In beiden Fällen gibt es ihn nicht mehr.
func _finish(s, how: String) -> void:
	if how != "asteroid_home":
		_move(s, [])
	elif real:
		brought.append(load.rock.id)
		moved.erase(load.rock.id)
	_unload(s)
	rocks.erase(at)
	resting = ""
	if how != "":
		s.events.append(how)


## Beim Schieben: angekommen, in der Luft oder aus dem Bereich der Erde geflogen?
func _watch(s) -> void:
	if not s.at_home():
		_finish(s, "asteroid_gone")
	elif s.in_atmosphere():
		_finish(s, "asteroid_burned")
	elif s.thrust_now <= 0.0 and next_push(s)["way"] == 0.0:
		_finish(s, "asteroid_home")


## Hat die andere Person einen Asteroiden inzwischen abgeliefert oder verloren, ist er auch hier kein Ziel mehr.
func check(s, _dt: float) -> void:
	if load != null:
		_watch(s)
		return
	for id in rocks.keys():
		if yard.is_gone(rocks[id].id):
			rocks.erase(id)
			s.targets.erase(id)
			if s.target == id:
				s.target = "mond"
	if resting != "" and (not s.at_home() or s.target_relative(resting)[4] > AWAY):
		resting = ""


func loss(s) -> Array:
	if s.busy != self:
		return []
	return ["Asteroid gerammt", "mit %.1f m/s, abprallen geht bis %d m/s" % [s.impact_speed, int(Flight.CRASH)], " am Asteroiden"]


## Wer den Flug beim Schieben beendet, lässt dabei los.
func result(s, view) -> Array:
	var out: Array = []
	if yard == null or not real:
		return out
	if load != null:
		_leave(s)
	for id in moved:
		var name: String = Shipyard.ASTEROIDS[Rock.size_of(id)]["name"]
		yard.drift[id] = moved[id]
		out.append([name, "verloren" if moved[id].is_empty() else "kreist jetzt in %d km Höhe" % roundi((moved[id][0] - s.RADIUS[s.ERDE]) / 1000.0)])
	for id in brought:
		var a: Dictionary = Shipyard.ASTEROIDS[Rock.size_of(id)]
		if yard.bring_in(view.camp, view.player, id) == "":
			continue
		out.append(["%s an der Werft" % a["name"], "%d Ladungen Erz" % a["ore"]])
		if a["money"] > 0:
			out.append(["Seltenes Erz geborgen", "+%d €" % a["money"]])
	return out


# --- Der Brocken ----------------------------------------------------------------------

## Form und Drehung eines Asteroiden, beides fest aus seiner Kennung. Bild und Regeln fragen hier, sonst träfe man etwas Unsichtbares.
class Rock:
	const WAVES := 5                    # so viele Wellen formen den Rand
	const ROUGH := 0.009                # Höhe der Beulen je Meter Halbmesser

	var id := ""
	var radius := 5.0                   # im Mittel, in Metern
	var spin := 0.0                     # rad/s, das Vorzeichen ist die Richtung
	var phase := 0.0                    # Lage zur Weltzeit 0
	var waves: Array = []               # [Beulen je Runde, Höhe als Anteil, Versatz]
	var mass := 3.0                     # in t
	var heavy := Vector2.ZERO           # sein Schwerpunkt, von der Mitte aus: Auf dieser Seite ist er schwerer

	## a ist ein Eintrag aus asteroids() der Raumwerft.
	func _init(a: Dictionary) -> void:
		id = a["id"]
		radius = a["radius"]
		var rng := RandomNumberGenerator.new()
		rng.seed = a["seed"]
		spin = deg_to_rad(a["turn"]) * (1.0 if rng.randf() < 0.5 else -1.0)
		phase = rng.randf() * TAU
		for k in range(2, WAVES + 2):
			waves.append([k, radius * ROUGH * rng.randf_range(0.6, 1.4) * 2.0 / k, rng.randf() * TAU])
		mass = a["mass"]
		heavy = Vector2.from_angle(rng.randf() * TAU) * radius * a["off"]

	## Aus der Kennung sein Name in ASTEROIDS der Raumwerft.
	static func size_of(which: String) -> String:
		return which.rstrip("0123456789")

	## Ein Asteroid, der schon gefangen ist und nicht mehr in asteroids() steht, id kommt aus caught. Er sieht aus wie unterwegs.
	static func caught(c, id: String) -> Rock:
		var size := size_of(id)
		return Rock.new(Shipyard.ASTEROIDS[size].merged({"id": id, "size": size, "seed": hash([c.seed_value, "asteroid", id])}))

	func turn(now: float) -> float:
		return wrapf(phase + spin * now, -PI, PI)

	## Abstand des Rands von der Mitte in dieser Richtung, vom Asteroiden aus gesehen.
	func edge(a: float) -> float:
		return radius * (1.0 + waves.reduce(func(sum: float, w: Array) -> float: return sum + w[1] * cos(w[0] * a + w[2]), 0.0))

	## Richtung nach außen, senkrecht auf dem Rand.
	func normal(a: float) -> Vector2:
		var climb: float = -radius * waves.reduce(func(sum: float, w: Array) -> float: return sum + w[0] * w[1] * sin(w[0] * a + w[2]), 0.0)
		return Vector2(edge(a), -climb).normalized().rotated(a)

	## Der ganze Umriss in so vielen Ecken, zum Zeichnen.
	func outline(corners: int) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in corners:
			var a := TAU * i / corners
			out.append(Vector2.from_angle(a) * edge(a))
		return out


# --- Schiff und Asteroid zusammen ----------------------------------------------------------------

## Der Asteroid sitzt vor der Nase, das Schiff schiebt. Liegt der gemeinsame Schwerpunkt neben der Schubachse, dreht der Schub beide,
## und zwar umso stärker, je mehr Schub. Die fliegende Person lenkt dagegen. Je schwerer der Brocken, desto träger das Ganze.
## Alle Orte stehen im Raster des Schiffs: die Nasenspitze ist 0, x zeigt nach vorn, y nach links.
class Load:
	const STEER := 65.0                 # so stark lenken Düsen und Triebwerk zusammen, in kNm
	const SLOW := 3.0                   # um so viel träger dreht sich alles, als es müsste, sonst hat niemand Zeit zu reagieren
	const CALMS := 0.04                 # so schnell wird die Drehung von selbst kleiner, je Sekunde

	var rock: Rock
	var spot := Vector2.ZERO            # Mitte des Asteroiden
	var lie := 0.0                      # seine Lage gegenüber der Nase
	var rate := 0.0                     # gemeinsame Drehung in rad/s, positiv = nach links
	var hand := 0.0                     # was die fliegende Person gerade lenkt
	var wait := true                    # die Taste vom Losschieben ist noch gedrückt
	var pushed := false                 # hat der Schub die Bahn schon geändert?

	func _init(what: Rock, where: Vector2, angle: float) -> void:
		rock = what
		spot = where
		lie = angle
		rate = what.spin

	## Länge des Schiffs, vom Heck bis zur Nase.
	func long(s) -> float:
		return Parts.total_height(s.segs)

	func heavy() -> Vector2:
		return spot + rock.heavy.rotated(lie)

	## Gemeinsamer Schwerpunkt.
	func middle(s) -> Vector2:
		var all := Parts.total_mass(s.segs)
		return (heavy() * rock.mass + Vector2(-long(s) * 0.5, 0.0) * (all - rock.mass)) / all

	## Trägheit in t·m²: der Brocken für sich und beide umeinander.
	func inertia(s) -> float:
		var all := Parts.total_mass(s.segs)
		var both := rock.mass * (all - rock.mass) / all
		return SLOW * (0.5 * rock.mass * rock.radius * rock.radius + both * (heavy() + Vector2(long(s) * 0.5, 0.0)).length_squared())

	## So stark dreht der Schub gerade, in kNm, positiv = nach links.
	func pull(s) -> float:
		return s.thrust_now * middle(s).y

	## Dreht der Schub stärker, als sich gegenlenken lässt?
	func overpowered(s) -> bool:
		return absf(pull(s)) > STEER * 0.95

	## Mehr Schub als diesen Anteil kann niemand gerade halten, 0 bis 1.
	func most(s) -> float:
		var full: float = Parts.engine_output(s.bottom(), s.levels, 0.0)[0]
		return clampf(STEER * 0.95 / maxf(full * absf(middle(s).y), 0.001), 0.0, 1.0)

	func turn(s, dt: float) -> void:
		pushed = pushed or s.thrust_now > 0.0
		rate += (pull(s) - hand * STEER) / inertia(s) * dt
		rate *= exp(-CALMS * dt)


# --- Die letzten Meter ----------------------------------------------------------------------

## Gerechnet wird wie an der Station um die Mitte des Asteroiden. Statt eines festen Platzes zählt jede Stelle des Rands:
## Wer dort sanft aufsetzt, ohne zu rutschen und gerade genug, hängt fest. Wer es nicht schafft, prallt ab.
class Flight extends "res://scripts/docking.gd":
	const TOUCH := 0.6                  # höchstens so schnell auf den Rand zu, in m/s
	const SLIDE := 0.2                  # höchstens so schnell am Rand entlang, in m/s
	const LEAN := 12.0                  # höchstens so schief zum Rand, in Grad
	const WIDE := 1.2                   # halbe Breite des Schiffs
	const KICK := 0.9                   # mindestens so schnell prallt es wieder ab, in m/s, sonst hilft einfach Weiterprobieren

	const LINE := 30.0                  # so lang ist das Seil des Ankers, in Metern
	const AIM := 60.0                   # so weit lässt er sich zur Seite richten, in Grad
	const SWIVEL := 40.0                # so schnell, in Grad je Sekunde
	const RELOAD := 1.5                 # so lange dauert es nach einem Fehlwurf, in Sekunden
	const REEL := 0.4                   # so schnell holt es das Seil ein, in m/s: langsamer als TOUCH, denn aufsetzen soll es sanft
	const PULL := 0.6                   # so stark zieht das Seil, in m/s²
	const LEAD := 0.4                   # und so stark führt es das Schiff mit der Drehung mit
	const HELD := 0.5                   # so schnell darf die Nase rutschen, wenn das Seil sie hält, in m/s

	var rock: Rock
	var anchored := false
	var aim := 0.0                      # wohin der Anker zeigt, gegenüber der Nase, im Bogenmaß
	var mark := 0.0                     # Stelle des Rands, an der er sitzt, vom Asteroiden aus gesehen
	var rope := 0.0                     # so lang ist das Seil gerade
	var reload := 0.0
	var free := false                   # die Taste rückwärts war seit dem Aufsetzen schon einmal los
	var why := ""                       # warum es zuletzt nicht gehalten hat: "schnell", "rutscht" oder "schief"
	var spot := Vector2.ZERO            # Ort und Richtung des Schiffs im Asteroiden, solange es festhängt
	var lie := 0.0

	func _init(what: Rock, ship_length: float, from: float, speed: float, now: float) -> void:
		super({"uid": what.id, "port": Vector2.ZERO, "normal": Vector2.RIGHT, "boxes": [], "spin": rad_to_deg(what.spin)}, ship_length, from, speed, what.turn(now))
		length = ship_length
		rock = what

	## Wie der Anflug steht, gemessen an der Stelle des Rands vor der Nase: Abstand, Tempo darauf zu und daran entlang, Schieflage.
	## far bleibt INF, denn ob es hält, entscheidet hier erst die Berührung in _collide().
	func reading() -> Dictionary:
		var p := tip()
		var a := p.angle() - turn
		var out := rock.normal(a).rotated(turn)
		var above := p - Vector2.from_angle(p.angle()) * rock.edge(a)
		var move := _speed_at(p) + Vector2(-spin * above.y, spin * above.x)      # der Rand dreht mit, der Raum darüber nicht
		return {"off": 0.0, "gap": p.length() - rock.edge(a), "far": INF, "speed": move.length(), "closing": -move.dot(out), "slide": move.dot(out.orthogonal()), "tilt": rad_to_deg(angle_difference((-out).angle(), ang))}

	## Warum das Schiff so nicht halten würde, "" wenn alles passt.
	func problem() -> String:
		var r := reading()
		if r["closing"] > TOUCH:
			return "schnell"
		if absf(r["slide"]) > slip():
			return "rutscht"
		return "schief" if absf(r["tilt"]) > LEAN else ""

	## So schnell darf die Nase am Rand entlang rutschen.
	func slip() -> float:
		return HELD if anchored else SLIDE

	## Was die zweite Person tut: turn und thrust von -1 bis 1, throw genau einen Schritt lang.
	func crew(dt: float, turning: float, thrust: float, throw: bool) -> void:
		reload = maxf(0.0, reload - dt)
		aim = clampf(aim - turning * deg_to_rad(SWIVEL) * dt, -deg_to_rad(AIM), deg_to_rad(AIM))
		if throw and anchored:
			anchored = false
			events.append("free")
		elif throw and reload <= 0.0:
			_throw()
		if anchored:
			_tug(dt, thrust)

	## Wo der Anker auftrifft, wenn er jetzt fliegt: Winkel am Rand, INF wenn er ihn verfehlt.
	func target() -> float:
		var way := Vector2.from_angle(ang + aim)
		var far := 0.0
		while far <= LINE:
			var p := tip() + way * far
			if p.length() <= rock.edge(p.angle() - turn):
				return wrapf(p.angle() - turn, -PI, PI)
			far += 0.2
		return INF

	## Wo der Anker gerade sitzt.
	func hook() -> Vector2:
		return Vector2.from_angle(mark + turn) * rock.edge(mark)

	func _throw() -> void:
		var hit_at := target()
		if hit_at == INF:
			reload = RELOAD
			events.append("miss")
			return
		mark = hit_at
		anchored = true
		rope = (hook() - tip()).length()
		events.append("anchor")

	## Ein straffes Seil zieht zum Anker und nimmt das Schiff mit der Drehung mit. Bremsen kann es nicht, schieben auch nicht.
	func _tug(dt: float, thrust: float) -> void:
		var way := hook() - tip()
		var far := way.length()
		rope = clampf(rope - thrust * REEL * dt, maxf(0.0, far - 1.5), LINE)
		if far < 0.01 or far < rope - 0.1:
			return
		way /= far
		var move := _speed_at(tip())
		var closing := move.dot(way)
		var want := clampf(far - rope, 0.0, REEL)
		var aside := move - way * closing
		var push := way * minf(maxf(want - closing, 0.0), PULL * dt) - aside.limit_length(LEAD * dt)
		vx += push.x
		vy += push.y

	func _collide() -> void:
		var nose := Vector2.from_angle(ang)
		var side := nose.orthogonal() * WIDE
		var c := Vector2(x, y)
		var half := length * 0.5
		var points: Array = [tip(), c + nose * (half - 1.5) + side, c + nose * (half - 1.5) - side, c + side, c - side, c - nose * half + side, c - nose * half - side]
		for i in points.size():
			var p: Vector2 = points[i]
			var a := p.angle() - turn
			var deep := rock.edge(a) - p.length()
			if deep <= 0.0:
				continue
			if i == 0:
				why = problem()
				if why == "":
					_grab()
					return
			_bounce(p, rock.normal(a).rotated(turn), deep)
			return

	func _grab() -> void:
		hit = _speed_at(tip()).length()
		docked = true
		anchored = false
		spot = Vector2(x, y).rotated(-turn)
		lie = ang - turn
		rest(0.0)

	## Prallt ab wie an der Station. Zu hart, und das Schiff ist hin.
	func _bounce(p: Vector2, out: Vector2, deep: float) -> void:
		var into := -_speed_at(p).dot(out)
		x += out.x * (deep + 0.02)
		y += out.y * (deep + 0.02)
		if into <= 0.0:
			return
		hit = into
		if into > CRASH:
			crashed = true
			return
		var back := maxf(into * 1.35, into + KICK)
		vx += out.x * back
		vy += out.y * back
		om *= 0.4
		if into > 0.1:
			events.append("bump")

	## Festgehalten: Das Schiff wandert mit dem Rand mit.
	func rest(dt: float) -> void:
		turn = wrapf(turn + spin * dt, -PI, PI)
		var mid := spot.rotated(turn)
		x = mid.x
		y = mid.y
		vx = -spin * y
		vy = spin * x
		om = spin
		ang = wrapf(lie + turn, -PI, PI)
