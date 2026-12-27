extends "res://scripts/challenges/challenge.gd"
## Einen taumelnden Asteroiden greifen: hinfliegen, mit seiner Drehung mitziehen und die Nase sanft aufsetzen, dann halten die Klammern.
## Gerechnet werden die letzten Meter ganz unten in Flight. Welche Asteroiden es diese Woche gibt, weiß projects/shipyard.gd.
##
## Größere drehen schneller, sind krummer und ziehen weiter draußen vorbei. Loslassen geht immer: rückwärts, sobald die Klammern sitzen.
## Mit dem Asteroiden bremsen kommt mit Issue 110, die zweite Person mit Issue 111.
##
## Merker am Schiff: asteroid (Kennung aus asteroids(), solange die Klammern halten).
## Ereignisse: asteroid_near (Anflug beginnt), asteroid_taken (die andere Person ist schon dran), asteroid_bump, asteroid_again (zu weit weg),
## asteroid_grabbed, asteroid_off.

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

var yard = null                     # projects/shipyard.gd, null solange es keine Werft gibt
var rocks := {}                     # Ziel -> Rock, was diese Woche zu holen ist

var flight: Flight = null           # läuft, solange ein Schiff am Asteroiden ist
var at := ""                        # das Ziel, um das es dabei geht
var view_up := 0.0                  # dabei bleibt das Bild stehen, sonst wandert die Lenkung unter der Hand
var resting := ""                   # an diesem Ziel ist gerade nichts zu tun, bis das Schiff weg war


func begin(s, view) -> void:
	yard = view.camp.team.projects["shipyard"]
	for a in yard.asteroids(view.camp):
		var id: String = GOAL + a["size"]
		rocks[id] = Rock.new(a)
		s.targets.append(id)


# --- Ankommen ----------------------------------------------------------------------

func wants(_s, id: String) -> bool:
	return rocks.has(id) and id != resting


func quiet(_s, id: String) -> bool:
	return id != "" and id == resting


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
	flight.step(dt, s.throttle_input, s.turn_input if s.strafe else 0.0, 0.0 if s.strafe else s.turn_input)
	s.felt_g = lerpf(s.felt_g, absf(s.throttle_input) * Flight.PUSH / 9.81, minf(1.0, dt * 4.0))
	_follow(s)
	s.events.append_array(flight.events.map(func(e: String) -> String: return "asteroid_" + e))
	flight.events.clear()
	if flight.crashed:
		s.impact_speed = flight.hit
		s.outcome = "crash"
	elif flight.docked:
		s.flags["asteroid"] = flight.uid
		s.events.append("asteroid_grabbed")


## Die Klammern halten, das Schiff taumelt mit, bis die fliegende Person rückwärts drückt. Wer beim Aufsetzen noch bremst, lässt nicht gleich los.
func _hold(s, dt: float) -> void:
	flight.rest(dt)
	_follow(s)
	s.felt_g = lerpf(s.felt_g, 0.0, minf(1.0, dt * 4.0))
	if s.throttle_input > -0.5:
		flight.free = true
	elif flight.free:
		_let_go(s)


func _let_go(s) -> void:
	s.vx -= cos(s.ang) * PUSH_OFF
	s.vy -= sin(s.ang) * PUSH_OFF
	s.flags.erase("asteroid")
	resting = at
	take_over(s, null)
	s.events.append("asteroid_off")


## Hat die andere Person einen Asteroiden inzwischen abgeliefert, ist er auch hier kein Ziel mehr.
func check(s, _dt: float) -> void:
	for id in rocks.keys():
		if rocks[id].id in yard.caught:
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

	## Ein Asteroid, der schon gefangen ist und nicht mehr in asteroids() steht, id kommt aus caught. Er sieht aus wie unterwegs.
	static func caught(c, id: String) -> Rock:
		var size := id.rstrip("0123456789")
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


# --- Die letzten Meter ----------------------------------------------------------------------

## Gerechnet wird wie an der Station um die Mitte des Asteroiden. Statt eines festen Platzes zählt jede Stelle des Rands:
## Wer dort sanft aufsetzt, ohne zu rutschen und gerade genug, hängt fest. Wer es nicht schafft, prallt ab.
class Flight extends "res://scripts/docking.gd":
	const TOUCH := 0.6                  # höchstens so schnell auf den Rand zu, in m/s
	const SLIDE := 0.2                  # höchstens so schnell am Rand entlang, in m/s
	const LEAN := 12.0                  # höchstens so schief zum Rand, in Grad
	const WIDE := 1.2                   # halbe Breite des Schiffs
	const KICK := 0.9                   # mindestens so schnell prallt es wieder ab, in m/s, sonst hilft einfach Weiterprobieren

	var rock: Rock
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
		if absf(r["slide"]) > SLIDE:
			return "rutscht"
		return "schief" if absf(r["tilt"]) > LEAN else ""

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
