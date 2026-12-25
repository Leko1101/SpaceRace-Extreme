extends "res://scripts/challenges/challenge.gd"
## Am drehenden Ring des Luxushotels andocken: ein Modul an seinen Platz bringen oder mit Gästen an einem Dock anlegen.
## Das Dock läuft im Kreis, die Spieler fliegen mit. Gerechnet werden die letzten Meter ganz unten in Flight.
##
## Die zweite Person steuert den Ring. Bis FREE herunter kostet das nichts, darunter schweben die Gäste aus den Betten, und das Hotel
## verliert bis Sonntag Sterne. Gebremst wird nur der Ring dieses Fluges. Was davon für die Welt zählt, bucht erst die Abrechnung.
##
## Merker am Schiff: dock_hotel und dock_kreuzfahrt (angelegt, das prüft mission.gd), ring_module (Kennung des angedockten Moduls).

const Hotel = preload("res://scripts/projects/hotel.gd")
const Parts = preload("res://scripts/parts.gd")

const READY := true
const GOALS := {"hotel": {"name": "Luxushotel", "r": 175000.0, "start": 0.9}}
const ROLE := {"id": "ring", "name": "Ring steuern", "text": "Je langsamer der Ring, desto leichter das Andocken. Unter 1,2°/s schweben die Gäste aus den Betten, das kostet Sterne.",
	"keys": [["thr", "Ring schneller, langsamer"]]}

const ASK := 0.25                   # so oft fragt der Anflug, ob sich das Hotel geändert hat, in Sekunden
const FREE := 1.2                   # bis hierher darf der Ring langsamer werden, in Grad je Sekunde
const GRACE := 2.0                  # so lange dauert es darunter, bis die Gäste schweben, in Sekunden
const BRAKE := 0.25                 # so schnell ändert die zweite Person das Tempo, in Grad je Sekunde²
const RUN_UP := 0.1                 # so schnell läuft der Ring von allein wieder an
const SWAY := 0.1                   # so viel vom Taumeln schwenkt das Dock hin und her
const SWAY_FULL := 12.0             # stärkeres Taumeln macht das Andocken nicht noch schwerer, in Grad
const STAY := 2.0                   # so lange steigen die Gäste mindestens aus, in Sekunden
const AWAY := 4000.0                # erst so weit weg beginnt ein neuer Anflug, in Metern

var hotel = null                    # projects/hotel.gd, null solange das Hotel nicht begonnen ist
var joint = null
var pilot := 0
var feel := Callable()              # Komfort der Gäste bei dieser Grenze: feel(ship, g) -> 0 bis 1, aus mission.gd
var guests: Array = []              # offene Gästeaufträge beim Start
var moods := {}                     # abgesetzte Gäste: Auftrag -> Komfort

var flight: Flight = null           # läuft, solange ein Schiff am Ring ist
var view_up := 0.0                  # dabei bleibt das Bild stehen, sonst wandert die Lenkung unter der Hand
var lie := 0.0                      # Lage des Rings ohne Taumeln, im Bogenmaß
var rate := 0.0                     # so schnell dreht er gerade, in Grad je Sekunde
var known := false                  # ab dem ersten Anflug rechnet dieser Flug den Ring selbst weiter
var full := 0.0                     # so schnell dreht er ungebremst
var wobble := 0.0                   # Taumeln in Grad, folgt weich einem Umbau
var shaky := 0.0
var wait := 0.0
var slow := 0.0                     # so lange schweben die Gäste schon
var resting := false                # hier ist gerade nichts mehr zu tun, bis das Schiff weg war
var toured := false                 # nach dem Besuch im Hotel beim Mond gewesen


func begin(_s, view) -> void:
	var home = view.camp.team.projects["hotel"]
	if home.modules.is_empty():
		return
	hotel = home
	joint = view.joint
	pilot = view.player
	var mission = view.mission
	feel = func(ship, g: float) -> float: return mission.comfort(ship, g)
	guests = view.camp.open_contracts().filter(func(c: Dictionary) -> bool: return c["type"] == "dock" and c.has("g") and c["target"] in ["hotel", "kreuzfahrt"])
	_s.targets.append("hotel")


# --- Gäste ---------------------------------------------------------------------

## So viel g vertragen die Gäste an Bord, INF wenn keine mitfliegen.
func limit(s) -> float:
	var out := INF
	if s.crewed():
		for c in guests:
			if not moods.has(c["id"]):
				out = minf(out, c["g"])
	return out


## Wer hier aussteigt, vergisst alles, was danach kommt: Der Heimflug zählt nicht mehr.
func _drop_guests(s) -> void:
	for c in guests:
		if s.flags.has("dock_" + c["target"]) and not moods.has(c["id"]):
			moods[c["id"]] = feel.call(s, c["g"])


# --- Der Ring --------------------------------------------------------------------

## Lage des Rings jetzt samt Taumeln, für Anflug und Bild.
func turn(s) -> float:
	return lie + _sway(s) if known else hotel.angle_at(s.now()) + _tilt(s, hotel.wobble(), 1.0)


func _sway(s) -> float:
	return _tilt(s, wobble, rate / Hotel.RING_SPIN)


## Der Ring steht nicht nur schief, sein Dock schwenkt auch hin und her. Je langsamer er dreht, desto weniger.
func _tilt(s, degrees: float, part: float) -> float:
	return deg_to_rad(minf(degrees, SWAY_FULL) * SWAY) * part * sin(TAU * fmod(s.now(), Hotel.TILT_TIME) / Hotel.TILT_TIME)


func _look(s) -> void:
	wait = ASK
	full = hotel.spin()
	shaky = hotel.wobble()
	if known:
		return
	known = true
	lie = hotel.angle_at(s.now())
	rate = full
	wobble = shaky


func _spin_on(dt: float) -> void:
	lie = wrapf(lie + deg_to_rad(rate) * dt, -PI, PI)
	wobble = move_toward(wobble, shaky, 10.0 * dt)
	if joint == null or not joint.helping(pilot):
		rate = move_toward(rate, full, RUN_UP * dt)


## Die zweite Person bremst den Ring oder lässt ihn wieder laufen.
func assist(_s, hand: Dictionary, dt: float) -> void:
	rate = clampf(rate + hand["thrust"] * BRAKE * dt, 0.0, full)


## Schweben die Gäste zu lange, ist die Woche verdorben. Dreht der Ring diese Woche ohnehin langsam, ändert sich nichts mehr.
func _count_floating(s, dt: float) -> void:
	slow = slow + dt if rate < FREE else 0.0
	if slow > GRACE and full >= FREE and not s.flags.has("ring_slow"):
		s.flags["ring_slow"] = true
		s.events.append("ring_slow")


## Alles Feste am Ring: Module, die Strebe von der Nabe zum Empfang und die Gänge zu den Nachbarn.
static func walls(home) -> Dictionary:
	var fixed: Array = home.built()
	var half: float = Hotel.CELL * 0.5
	var out := {"walls": [], "tubes": []}
	for m in fixed:
		var a: float = home.column_angle(m["x"])
		out["walls"].append([home.ring_spot(Hotel.cell(m)), a, Vector2.ONE * half])
		for e in home.shared_edges(fixed, m):
			if e[0] == Vector2i.RIGHT:
				out["tubes"].append([home.row_radius(m["y"]), a, TAU / Hotel.AROUND])
	var inner: float = home.row_radius(Hotel.LOBBY.y) - half
	var down := Vector2.from_angle(home.column_angle(Hotel.LOBBY.x))
	out["walls"].append([down * (Hotel.HUB + inner) * 0.5, down.angle(), Vector2((inner - Hotel.HUB) * 0.5, Flight.TUBE)])
	return out


# --- Ankommen ----------------------------------------------------------------------

func _module(s) -> String:
	var id: String = s.find_payload("modul")
	return id if id != "" and Parts.part(id).get("place", "m") == "h" else ""


func _visits(s) -> bool:
	return s.crewed() and (not s.flags.has("dock_hotel") or toured and not s.flags.has("dock_kreuzfahrt"))


func wants(s, id: String) -> bool:
	return id == "hotel" and hotel != null and not resting and (_module(s) != "" or _visits(s))


func quiet(_s, id: String) -> bool:
	return id == "hotel" and resting


func arrive(s, id: String) -> bool:
	if id != "hotel" or not wants(s, id):
		return false
	var at := _berth(s)
	if at.is_empty():
		_refuse(s)
		return true
	_approach(s, at)
	return true


## Kein Weg, kein Dock: Gemeldet wird das einmal, bis das Schiff wieder weg war.
func _refuse(s) -> void:
	resting = true
	s.events.append("ring_no_way" if _module(s) != "" else "ring_full")


## Der Andockplatz samt Wänden, {} wenn es keinen gibt. Gäste legen am Dock an, das beim Ankommen am nächsten war.
func _berth(s) -> Dictionary:
	var at := {}
	if _module(s) != "":
		at = hotel.berth(_module(s))
	else:
		var all: Array = hotel.docks()
		var mine := all.filter(func(d: Dictionary) -> bool: return flight != null and d["uid"] == flight.uid)
		if not mine.is_empty():
			at = mine[0]
		elif not all.is_empty():
			var rel: Array = s.target_relative("hotel")
			var from := atan2(-rel[1], -rel[0]) if flight == null else atan2(flight.y, flight.x)
			at = all.reduce(func(a: Dictionary, b: Dictionary) -> Dictionary: return a if _beside(s, a, from) <= _beside(s, b, from) else b)
	return at if at.is_empty() else at.merged(walls(hotel))


func _beside(s, dock: Dictionary, from: float) -> float:
	return absf(angle_difference(dock["port"].angle() + turn(s), from))


func take_over(s, to: Flight) -> void:
	flight = to
	if to != null:
		s.busy = self
	elif s.busy == self:
		s.busy = null


## Bis hierher holt das Hotel das Schiff heran, die letzten Meter gehen von Hand.
func _approach(s, at: Dictionary) -> void:
	var rel: Array = s.target_relative("hotel")
	s.t += rel[4] / 20.0
	s.throttle = 0.0
	view_up = s.up_angle()
	_look(s)
	var bare: float = Parts.total_height(s.segs) - (Parts.PARTS["modul"]["h"] if _module(s) != "" else 0.0)
	take_over(s, Flight.new(at, bare, atan2(-rel[1], -rel[0]), rel[5], turn(s), _module(s) != ""))
	s.events.append("ring_docking")
	_follow(s)


## Setzt das Schiff dorthin, wo es beim Andocken relativ zum Hotel gerade ist.
func _follow(s) -> void:
	var at: Array = s.target_state("hotel", s.now())
	var half := flight.length * 0.5
	s.ang = flight.ang
	s.x = at[0] + flight.x - cos(s.ang) * half
	s.y = at[1] + flight.y - sin(s.ang) * half
	s.vx = at[2] + flight.vx
	s.vy = at[3] + flight.vy
	s.om = 0.0


func up(_s) -> float:
	return view_up


# --- Am Ring --------------------------------------------------------------------------

func step(s, dt: float) -> void:
	wait -= dt
	if wait <= 0.0:
		_look(s)
		var at := _berth(s) if not flight.berthed else {}
		if at.is_empty() and not flight.berthed:
			_let_go(s, "Zum Ring führt gerade kein Weg.")
			_refuse(s)
			return
		if not at.is_empty():
			flight.refresh(at)
	_spin_on(dt)
	flight.spin = angle_difference(flight.turn, turn(s)) / dt
	if flight.berthed:
		_stay(s, dt)
		return
	if joint != null:
		joint.offer(pilot, self, s, ROLE)
	_count_floating(s, dt)
	flight.step(dt, s.throttle_input, s.turn_input if s.strafe else 0.0, 0.0 if s.strafe else s.turn_input)
	s.felt_g = lerpf(s.felt_g, absf(s.throttle_input) * Flight.PUSH / 9.81, minf(1.0, dt * 4.0))
	_follow(s)
	s.events.append_array(flight.events.map(func(e: String) -> String: return "ring_" + e))
	flight.events.clear()
	if flight.hardest > Flight.SOFT:
		s.flags["ring_hard"] = maxf(s.flags.get("ring_hard", 0.0), flight.hardest)
	if flight.crashed:
		s.impact_speed = flight.hit
		s.outcome = "crash"
	elif flight.docked:
		if flight.cargo:
			_release(s)
		else:
			_moor(s)


## Der Anflug ist vorbei. Beim nächsten in diesem Flug darf die zweite Person wieder helfen.
func _let_go(s, why: String) -> void:
	take_over(s, null)
	_thank(why)


func _thank(why: String) -> void:
	if joint != null and joint.owner == self:
		joint.end(why, true)


## Das Modul bleibt, das Schiff löst sich davon und treibt langsam nach außen.
func _release(s) -> void:
	s.flags["ring_module"] = flight.uid
	s.flags["ring_turn"] = lie
	s.remove_payload("modul")
	var out := flight.normal.rotated(flight.turn)
	var foot := flight.port_now() + out * (Hotel.CELL + 0.3 + Parts.total_height(s.segs))
	var at: Array = s.target_state("hotel", s.now())
	s.ang = (-out).angle()
	s.x = at[0] + foot.x
	s.y = at[1] + foot.y
	s.vx = at[2] + out.x * 0.4 - flight.spin * foot.y
	s.vy = at[3] + out.y * 0.4 + flight.spin * foot.x
	resting = true
	_let_go(s, "Das Modul sitzt am Ring.")
	s.events.append("ring_module")


## Gäste steigen aus. Das Schiff hängt am Dock und dreht mit, bis die fliegende Person ablegt.
func _moor(s) -> void:
	s.flags["dock_hotel"] = true
	if toured:
		s.flags["dock_kreuzfahrt"] = true
	_drop_guests(s)
	flight.rest(0.0)
	_follow(s)
	_thank("Das Schiff hat am Hotel angelegt.")
	s.events.append("ring_docked")


func _stay(s, dt: float) -> void:
	flight.rest(dt)
	_follow(s)
	s.felt_g = lerpf(s.felt_g, 0.0, minf(1.0, dt * 4.0))
	if not can_leave() or s.throttle_input > -0.5:
		return
	var out := flight.normal.rotated(flight.turn)
	s.vx += out.x * 0.8
	s.vy += out.y * 0.8
	resting = true
	take_over(s, null)
	s.events.append("ring_off")


func can_leave() -> bool:
	return flight != null and flight.berthed and flight.stay >= STAY


## Nach dem Ablegen dreht der Ring weiter, und eine Kreuzfahrt merkt sich den Mond.
func check(s, dt: float) -> void:
	if hotel == null:
		return
	if known:
		_spin_on(dt)
	if s.flags.has("dock_hotel") and s.body == s.MOND:
		toured = true
	if resting and (not s.at_home() or s.target_relative("hotel")[4] > AWAY):
		resting = false


# --- Danach ------------------------------------------------------------------------------

func loss(s) -> Array:
	if s.busy != self:
		return []
	return ["Hotel gerammt", "mit %s m/s, abprallen geht bis %d m/s" % [Hotel.number(snappedf(s.impact_speed, 0.1)), int(Flight.CRASH)], " am Luxushotel"]


## Bucht, was dieser Flug für die Sterne bedeutet. Übungsflüge kommen hier nie an.
func result(s, view) -> Array:
	var out: Array = []
	if hotel == null:
		return out
	if s.flags.has("ring_module"):
		out.append(["Angedockt", hotel.find(s.flags["ring_module"]).get("name", "Modul")])
	if not moods.is_empty():
		var how: float = moods.values().min()
		hotel.welcome(how)
		out.append(["Komfort eurer Gäste", "%d %%" % roundi(how * 100.0)])
	for k in [["ring_hard", "grob", "Grob angedockt"], ["ring_slow", "gebremst", "Der Ring ist gebremst"]]:
		if s.flags.has(k[0]) and hotel.trouble(view.camp, k[1], s.now()) != "":
			out.append([k[2], "bis Sonntag −%s Stern" % Hotel.number(Hotel.TROUBLE[k[1]]["stars"])])
	return out


# --- Die letzten Meter ----------------------------------------------------------------------

## Die letzten Meter zum drehenden Ring des Luxushotels, von Hand geflogen: mit einem Modul auf der Nase oder mit Gästen an ein Dock.
##
## Gerechnet wird wie an der Station um die Mitte des Rings. Neu ist: Der Andockplatz läuft auf einem Kreis, sein Tempo ändert sich
## (Taumeln, jemand bremst den Ring), und die Wände sind rund. Wie schnell er dreht, sagt step() oben vor jedem Schritt in spin.
class Flight extends "res://scripts/docking.gd":
	const HUB := 10.0                   # Halbmesser der Nabe, dort innen ist kein Platz für Schiffe
	const TUBE := 1.1                   # halbe Dicke der Gänge zwischen den Modulen
	const SOFT := 0.5                   # bis zu diesem Tempo merken die Gäste nichts, in m/s
	const WIDE := 1.2                   # halbe Breite eines Schiffs ohne Modul auf der Nase

	var walls: Array = []               # Kästen im Ring: [Mitte, Winkel, halbe Größe]
	var tubes: Array = []               # Gänge: [Abstand von der Mitte, Anfang, Länge], beides im Bogenmaß
	var cargo := true                   # ein Modul sitzt auf der Nase
	var hardest := 0.0                  # stärkster Stoß bis jetzt, das Andocken zählt mit
	var berthed := false                # angelegt, das Schiff dreht mit dem Ring mit
	var stay := 0.0                     # seit so vielen Sekunden

	## at wie von berth() aus projects/hotel.gd, dazu walls und tubes. lie = Lage des Rings im Bogenmaß.
	func _init(at: Dictionary, ship_length: float, from: float, speed: float, lie: float, with_module: bool) -> void:
		super(at, ship_length, from, speed, lie)
		cargo = with_module
		if not cargo:
			length = ship_length
		refresh(at)

	func refresh(at: Dictionary) -> void:
		uid = at["uid"]
		port = at["port"]
		normal = at["normal"]
		walls = at["walls"]
		tubes = at["tubes"]

	func step(dt: float, forward: float, side: float, rot: float) -> void:
		super(dt, forward, side, rot)
		if docked:
			hit = reading()["speed"]
			hardest = maxf(hardest, hit)

	## Angelegt: Das Schiff hängt mit der Nase am Dock und wandert mit.
	func rest(dt: float) -> void:
		berthed = true
		stay += dt
		turn = wrapf(turn + spin * dt, -PI, PI)
		var out := normal.rotated(turn)
		var mid := port_now() + out * length * 0.5
		x = mid.x
		y = mid.y
		vx = -spin * y
		vy = spin * x
		om = spin
		ang = (-out).angle()

	## Wo die Mitte des Docks in so vielen Sekunden ist, wenn der Ring so weiterdreht.
	func port_in(secs: float) -> Vector2:
		return port.rotated(turn + spin * secs)

	## Wände aus Nabe, Gängen und Kästen. Der erste Punkt, der irgendwo drinsteckt, zählt.
	func _collide() -> void:
		for p in _corners():
			var push := _wall(p.rotated(-turn))
			if push != Vector2.ZERO:
				_bounce(p, push.rotated(turn))
				return

	func _corners() -> Array:
		var nose := Vector2.from_angle(ang)
		var wide := nose.orthogonal()
		var c := Vector2(x, y)
		var half := length * 0.5
		var out: Array = [c + nose * half, c, c - nose * half]
		var marks := [[half, HALF_BOX * 0.6], [half - Station.CELL, HALF_BOX * 0.6], [-half, WIDE]] if cargo else [[half - 1.5, WIDE], [0.0, WIDE], [-half, WIDE]]
		for m in marks:
			for k in [-1.0, 1.0]:
				out.append(c + nose * m[0] + wide * m[1] * k)
		return out

	## Kürzester Weg aus der Wand heraus, im Ring gemessen. Null, wenn der Punkt frei ist.
	func _wall(p: Vector2) -> Vector2:
		var far := p.length()
		if far < HUB:
			return p.normalized() * (HUB - far)
		for t in tubes:
			var depth: float = TUBE - absf(far - t[0])
			if depth > 0.0 and fposmod(p.angle() - t[1], TAU) < t[2]:
				return p.normalized() * depth * (1.0 if far > t[0] else -1.0)
		for w in walls:
			var d: Vector2 = (p - w[0]).rotated(-w[1])
			var deep: Vector2 = w[2] - d.abs()
			if deep.x > 0.0 and deep.y > 0.0:
				return (Vector2(signf(d.x) * deep.x, 0) if deep.x < deep.y else Vector2(0, signf(d.y) * deep.y)).rotated(w[1])
		return Vector2.ZERO

	## Prallt ab wie an der Station. Zu hart, und das Schiff ist hin.
	func _bounce(p: Vector2, push: Vector2) -> void:
		var n := push.normalized()
		var into := -_speed_at(p).dot(n)
		x += push.x + n.x * 0.02
		y += push.y + n.y * 0.02
		if into <= 0.0:
			return
		hardest = maxf(hardest, into)
		if into > CRASH:
			crashed = true
			hit = into
			return
		vx += n.x * into * 1.35
		vy += n.y * into * 1.35
		om *= 0.4
		if into > 0.25:
			hit = into
			events.append("bump")
