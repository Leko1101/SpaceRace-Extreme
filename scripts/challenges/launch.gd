extends "res://scripts/challenges/challenge.gd"
## Start des Sternenschiffs: der letzte Flug des Abends, in drei Phasen von Hand geflogen.
##
##   ablegen   Langsam aus dem Dock schweben, ohne die Wände zu berühren. Zählt für den Rumpf.
##   brennen   Auf Kurs drehen, zünden und den Kurs halten, obwohl der Antrieb das Schiff wegdrückt. Zählt für den Antrieb.
##   trennen   Weiter Kurs halten und jeden leeren Tank im richtigen Moment abwerfen. Zählt für die Energie.
##
## Jede Phase gibt eine Note: +1, 0 oder −1 für ihr Teil. Eine misslungene Phase kostet nur Reichweite, das Schiff fliegt immer weiter
## und geht nie verloren. Jede Phase endet auch von allein, wenn niemand etwas tut.
##
## Beginnen: s.challenges["launch"].start(s, schiff.status(camp)), nachdem begin() dran war. In jedem anderen Flug tut sie nichts.
## Am Ende steht s.outcome auf "away": Das Schiff ist unterwegs, weder gelandet noch verloren. result() bucht die Noten ins Sternenschiff.
##
## Zu zweit: Die andere Person darf jederzeit aus der Werkstatt einsteigen und übernimmt Schub, Stufen und Energie. Wer fliegt, lenkt nur noch.
## Hilft niemand, gehört alles der fliegenden Person, und die Energie ist ausgeglichen. Was wem gehört, steht unter „Zu zweit“.
##
## Eingaben: Schub, Lenken, die Haltetaste zum Schieben (s.strafe) und die Stufentaste. Die kommt wie immer über s.next_stage() an,
## siehe _pressed(). Ein Ort, der in input() die üblichen Tasten sperrt, muss next_stage() deshalb selbst aufrufen.
##
## Gerechnet wird neben der Welt: x nach rechts und y nach vorn im Dock, Winkel nach rechts positiv, Meter und Sekunden.
## Zum Zeichnen: phase, waiting, status und reading(). Neuigkeiten stehen als "launch_…" in s.events.

const READY := true

const PHASES: Array[String] = ["ablegen", "brennen", "trennen"]
const INFO := {
	"ablegen": {"name": "Ablegen", "part": "rumpf", "label": "Rumpf"},
	"brennen": {"name": "Kurs halten", "part": "antrieb", "label": "Antrieb"},
	"trennen": {"name": "Tanks abwerfen", "part": "energie", "label": "Energie"},
}
const GOOD := 0.85                  # ab hier ist eine Phase sehr gut
const FAIR := 0.5                   # ab hier geschafft, darunter misslungen
const WAIT := 20.0                  # so lange wartet das Schiff auf die Stufentaste, dann geht es von allein los

# Zu zweit. Der Text der Rolle folgt dem Flug, siehe _brief()
const ROLE := {"id": "antrieb", "name": "Antrieb und Energie", "text": "Du gibst Schub, wirfst die Tanks ab und verteilst die Energie.",
	"keys": [["thr", "Schub mehr, weniger"], ["payload", "lösen, zünden, Tank abwerfen"], ["turn", "Energie: Antrieb, Steuerung"]]}
const SHIFT := 0.8                  # so schnell wandert die Energie, 2 wäre von ganz links bis ganz rechts in einer Sekunde
const CALMER := 0.6                 # so viel weniger zieht und ruckt es mit aller Energie in der Steuerung
const WILDER := 2.5                 # und so viel mehr mit aller Energie im Antrieb
const ASIDE := 0.4                  # im Dock schieben die Steuerdüsen damit so viel kräftiger zur Seite, sonst so viel schwächer
const DRIVE := 0.2                  # so viel mehr leistet der Antrieb mit aller Energie, sonst so viel weniger

const HEIGHT := 100000.0            # hier schwebt das Dock über der Erde

# Ablegen
const GAP := 5.0                    # Platz neben dem Schiff auf jeder Seite
const MOUTH := 15.0                 # so viel länger als das Schiff ist das Dock
const FAST := 4.0                   # schneller verbrennt der Strahl das Dock und den eigenen Rumpf, in m/s
const SCORCH := 0.15                # so viel kostet jeder m/s darüber je Sekunde
const BUMP := 1.0                   # so viel kostet ein Stoß je m/s
const SCRAPE := 0.05                # und so viel jede Sekunde an der Wand
const PUSH := 0.6                   # Steuerdüsen nach vorn und hinten, in m/s² bei Masse 1
const SIDE := 0.35                  # und zur Seite
const SLIP := 0.35                  # so schnell treibt das Schiff zur Seite, wenn die Klammern aufgehen
const DOCK_TIME := 120.0            # danach zieht ein Schlepper das Schiff heraus, die Phase ist misslungen

# Kurs halten
const RATE := 0.35                  # Drehtempo bei voller Lenkung und Masse 1, in rad/s
const TURN := 0.6                   # Drehbeschleunigung
const AWAY := 0.12                  # je schiefer das Schiff liegt, desto stärker drückt der Antrieb es weiter weg
const SWAY := [[0.9, 0.05], [0.37, 0.04]]    # der Schub zieht hin und her: [Takt, Stärke in rad/s bei Vollgas]
const COURSE := 0.45                # so weit neben dem Dock liegt der Kurs, im Bogenmaß
const TRUE := 4.0                   # bis hierher zählt der Schub ganz, in Grad
const LOST := 20.0                  # ab hier gar nicht mehr
const BURN := 35.0                  # so lange reicht der Haupttank bei Vollgas, Masse 1 und Schub 1
const IDLE := 0.4                   # weniger Schub geht nicht, sonst geht der Antrieb aus
const START := 0.7                  # so viel Schub nach dem Zünden

# Tanks abwerfen
const TANK := 9.0                   # so lange reicht ein Tank
const EARLY := 0.2                  # mit so viel Rest abgeworfen ist er nichts mehr wert
const CALM := 1.0                   # so lange nach dem Leerwerden kostet das Warten nichts, in Sekunden
const TEAR := 5.0                   # dann reißt er von selbst ab
const KICK := 0.35                  # Ruck beim Abwerfen in rad/s
const LOCK := 0.4                   # so lange gilt die Taste danach nicht, gegen doppeltes Drücken

var status := {}                    # aus projects/starship.gd, leer solange dieser Flug nicht der Start ist
var phase := ""                     # aus PHASES, "" vorher, "fertig" danach
var waiting := false                # wartet auf die Stufentaste: Klammern lösen oder zünden
var clock := 0.0                    # seit so vielen Sekunden
var scores := {}                    # geflogene Phasen -> 0 bis 1
var booked := false

var joint = null
var pilot := 0
var role := {}                      # Kopie von ROLE mit dem Text für diesen Augenblick
var energy := 0.0                   # -1 = alles in den Antrieb, 1 = alles in die Steuerung, wirkt nur zu zweit
var gas := 0.0                      # Schubhebel der zweiten Person
var tap := false                    # ihre Nutzlasttaste, gilt für den nächsten Schritt

# Das Schiff, wie es gebaut ist
var mass := 1.0                     # ein großer Rumpf macht träge
var power := 1.0                    # ein starker Antrieb brennt kürzer
var grip := 1.0                     # mehr Energie dreht schneller an
var length := 56.0
var width := 11.0                   # nur fürs Bild, der Platz daneben ist immer GAP
var tanks := 2                      # so viele wirft es ab

var x := 0.0
var y := 0.0
var vx := 0.0
var vy := 0.0
var head := 0.0                     # Richtung der Nase, 0 = von der Erde weg
var om := 0.0
var course := 0.0                   # dorthin soll sie zeigen
var look := 0.0                     # dorthin zeigt oben im Bild, folgt weich dem Kurs
var side := 1.0                     # auf welche Seite es zuerst zieht
var wear := 0.0                     # Schaden beim Ablegen, 0 bis 1
var touching := false

var throttle := 0.0
var fuel := 1.0                     # Haupttank
var gain := 0.0                     # was davon auf Kurs verbrannt ist
var speed := 0.0                    # schon gewonnenes Tempo in m/s
var level := 1.0                    # der Tank, der gerade brennt
var dropped := 0
var late := 0.0                     # so lange hängt er schon leer am Schiff
var lock := 0.0
var drops: Array = []               # Wertung je Tank, 0 bis 1
var shed_time := 0.0                # so lange läuft das Abwerfen schon
var held := 0.0                     # davon auf Kurs
var climb := 0.0                    # Weg seit dem Dock


# --- Beginn --------------------------------------------------------------------------

func begin(_s, view) -> void:
	joint = view.joint
	pilot = view.player


## Macht aus diesem Flug den Start. what kommt aus status() des Sternenschiffs, daraus folgt, wie schwer er wird.
func start(s, what: Dictionary) -> void:
	status = what
	var value := func(part: String) -> float: return what["parts"][part]["value"] - 1.0
	mass = 1.0 + 0.12 * value.call("rumpf") + 0.04 * value.call("passagiere")
	power = 1.0 + 0.15 * value.call("antrieb")
	grip = 1.0 + 0.05 * value.call("energie")
	length = 56.0 + 5.0 * value.call("rumpf")
	width = 11.0 + 1.2 * value.call("rumpf")
	role = ROLE.duplicate(true)
	tanks = 2 + int(value.call("rumpf") >= 3.0) + int(value.call("rumpf") >= 6.0)
	side = 1.0 if hash(int(s.epoch)) % 2 == 0 else -1.0
	course = COURSE * side
	s.busy = self
	s.grounded = false
	s.ignited = true
	s.sas = 0
	s.body = s.ERDE
	s.x = 0.0
	s.y = s.RADIUS[s.ERDE] + HEIGHT
	_arm(s)
	_enter(s, "ablegen", true)
	_follow(s, 0.0)


func _enter(s, what: String, wait: bool) -> void:
	phase = what
	waiting = wait
	clock = 0.0
	s.events.append("launch_" + what)


## Die Stufentaste ruft s.next_stage(). Das Schiff hat hier keine Stufen, deshalb steht es auf „Triebwerk streikt“: Dann löscht
## next_stage() nur diesen Merker, und genau daran ist der Druck zu erkennen.
func _arm(s) -> void:
	s.stalled = true


func _pressed(s) -> bool:
	var out: bool = not s.stalled
	_arm(s)
	if helped():
		out = tap
	tap = false
	return out


# --- Zu zweit ------------------------------------------------------------------------

## Hat gerade die andere Person Schub, Stufen und Energie?
func helped() -> bool:
	return joint != null and joint.owner == self and joint.helping(pilot)


func assist(_s, hand: Dictionary, dt: float) -> void:
	gas = hand["thrust"]
	tap = tap or hand["payload"]
	energy = clampf(energy + hand["turn"] * SHIFT * dt, -1.0, 1.0)
	_brief()


func _thrust(s) -> float:
	return gas if helped() else s.throttle_input


## So stark ziehen Schub und Abwürfe mit dieser Verteilung am Schiff, 1 = wie allein.
func unrest() -> float:
	return 1.0 - (CALMER if energy > 0.0 else WILDER) * energy if helped() else 1.0


## So kräftig schieben im Dock die Steuerdüsen zur Seite.
func aside() -> float:
	return 1.0 + ASIDE * energy if helped() else 1.0


## Und so viel leistet der Antrieb.
func drive() -> float:
	return 1.0 - DRIVE * energy if helped() else 1.0


## Sagt der helfenden Person, was gerade zu tun ist.
func _brief() -> void:
	var r := reading()
	var line := ""
	if phase == "ablegen" and waiting:
		line = "Löse die Klammern, wenn Spieler %d bereit ist, von allein in %d s." % [pilot + 1, ceili(r["wait"])]
	elif phase == "ablegen":
		line = "%s Tempo %s m/s, höchstens %d." % ["Zu schnell, bremse!" if r["speed"] > FAST else "Schiebe das Schiff langsam hinaus.", _number(r["speed"]), int(FAST)]
	elif waiting:
		line = "%s Von allein in %d s." % ["Auf Kurs: jetzt zünden!" if absf(r["off"]) <= TRUE else "Noch %d° neben dem Kurs, warte mit dem Zünden." % roundi(absf(r["off"])), ceili(r["wait"])]
	elif phase == "brennen":
		line = "Schub %d %%, Haupttank %d %%, %d° neben dem Kurs." % [roundi(throttle * 100.0), ceili(fuel * 100.0), roundi(absf(r["off"]))]
	elif level <= 0.0:
		line = "Tank %d ist leer: jetzt abwerfen!" % (dropped + 1)
	else:
		line = "Tank %d von %d: noch %d %%, erst leer abwerfen. Schub %d %%, %d° neben dem Kurs." % [dropped + 1, tanks, ceili(level * 100.0), roundi(throttle * 100.0), roundi(absf(r["off"]))]
	var share := roundi(50.0 + 50.0 * energy)
	role["text"] = "%s Energie: Antrieb %d %%, Steuerung %d %%." % [line, 100 - share, share]


# --- Flug ----------------------------------------------------------------------------

func step(s, dt: float) -> void:
	if joint != null:
		joint.offer(pilot, self, s, role)
	clock += dt
	lock = maxf(0.0, lock - dt)
	var press := _pressed(s)
	if waiting and (press or clock > WAIT):
		_go(s)
		press = false
	match phase:
		"ablegen": _undock(s, dt)
		"brennen": _burn(s, dt)
		"trennen": _shed(s, dt, press)
	_follow(s, dt)


## Klammern auf oder Zündung.
func _go(s) -> void:
	waiting = false
	clock = 0.0
	if phase == "ablegen":
		vx = SLIP * side
		om = 0.012 * side
		s.events.append("launch_free")
	else:
		throttle = START
		s.events.append("launch_ignite")


func _score(s, value: float) -> void:
	scores[phase] = clampf(value, 0.0, 1.0)
	s.events.append("launch_" + ["bad", "fair", "good"][grade(phase) + 1])


func _undock(s, dt: float) -> void:
	if waiting:
		return
	var rot: float = 0.0 if s.strafe else s.turn_input
	var forward := Vector2(sin(head), cos(head))
	var right := Vector2(cos(head), -sin(head))
	var push: Vector2 = (forward * _thrust(s) * PUSH * drive() + right * (s.turn_input if s.strafe else 0.0) * SIDE * aside()) / mass
	vx += push.x * dt
	vy += push.y * dt
	x += vx * dt
	y += vy * dt
	om = move_toward(om, rot * RATE * 0.3 / sqrt(mass), TURN * 0.15 * grip / mass * dt) if absf(rot) > 0.05 else move_toward(om, 0.0, 0.01 * dt)
	head += om * dt
	wear += maxf(0.0, Vector2(vx, vy).length() - FAST) * SCORCH * dt
	_walls(s, dt)
	if y < 0.0:                         # hinten ist das Dock zu
		y = 0.0
		vy = maxf(0.0, vy)
	if y > length + MOUTH:
		_score(s, 1.0 - wear)
		_enter(s, "brennen", true)
	elif clock > DOCK_TIME:
		s.events.append("launch_towed")
		_score(s, 0.0)
		_enter(s, "brennen", true)


## So viel Platz ist an der engsten Stelle noch: [links, rechts]. INF, sobald das Schiff ganz draußen ist.
func room() -> Array:
	var out := [INF, INF]
	for end in [-0.5, 0.5]:
		if y + end * length * cos(head) > length * 0.5 + MOUTH:
			continue                    # dieses Ende ist schon im Freien
		var at: float = x + end * length * sin(head)
		out[0] = minf(out[0], at + GAP)
		out[1] = minf(out[1], GAP - at)
	return out


## An der Wand prallt das Schiff sanft ab. Es zählt, wie schnell das Ende war, das sie trifft.
func _walls(s, dt: float) -> void:
	var hit := false
	for end in [-0.5, 0.5]:
		if y + end * length * cos(head) > length * 0.5 + MOUTH:
			continue
		var at: float = x + end * length * sin(head)
		if absf(at) <= GAP:
			continue
		hit = true
		var way := signf(at)
		var into: float = (vx + end * length * om * cos(head)) * way
		x -= way * (absf(at) - GAP)
		if into > 0.0:
			vx -= way * into * 0.8
			om -= way * signf(end) * into * 0.5 / length
			if not touching:
				wear += into * BUMP
				s.impact_speed = into
				s.events.append("launch_bump")
	if hit:
		wear += SCRAPE * dt
	touching = hit


## Drehen gegen den Schub, der hin und her zieht. Beides gilt auch beim Abwerfen.
func _steer(s, dt: float) -> void:
	var pull := 0.0
	if not waiting:
		for w in SWAY:
			pull += w[1] * sin(clock * w[0] + 0.6) * side
		pull = pull * throttle * throttle + clampf(off() * AWAY, -0.2, 0.2)
		pull *= unrest()
	om = move_toward(om, s.turn_input * RATE / sqrt(mass) + pull, TURN * grip / mass * dt)
	head = wrapf(head + om * dt, -PI, PI)
	if not waiting:
		throttle = clampf(throttle + _thrust(s) * 0.6 * dt, IDLE, 1.0)
		speed += throttle * power * drive() / mass * on_course() * 30.0 * dt


## Abstand vom Kurs im Bogenmaß, nach rechts positiv.
func off() -> float:
	return angle_difference(course, head)


## So viel vom Schub zählt gerade, 0 bis 1.
func on_course() -> float:
	return clampf(inverse_lerp(LOST, TRUE, absf(rad_to_deg(off()))), 0.0, 1.0)


## Wer mehr Gas gibt, nutzt den Treibstoff besser aus, muss aber stärker gegenlenken.
func thrift() -> float:
	return 0.8 + 0.2 * throttle


## So lange reicht ein voller Tank mit dieser Grundzeit bei Vollgas.
func lasts(secs: float) -> float:
	return secs * clampf(mass / power, 0.7, 1.5)


func _burn(s, dt: float) -> void:
	_steer(s, dt)
	if waiting:
		return
	var use := minf(fuel, throttle * dt / lasts(BURN))
	fuel -= use
	gain += use * on_course() * thrift() * drive()
	if fuel <= 0.0:
		_score(s, gain)
		var before := clock
		_enter(s, "trennen", false)
		clock = before                   # der Schub zieht im selben Takt weiter


func _shed(s, dt: float, press: bool) -> void:
	_steer(s, dt)
	shed_time += dt
	held += on_course() * drive() * dt
	if level > 0.0:
		level = maxf(0.0, level - throttle * dt / lasts(TANK))
		if level <= 0.0:
			s.events.append("launch_empty")
	else:
		late += dt
	if press and lock <= 0.0:
		_drop(s, 1.0 - level / EARLY if level > 0.0 else 1.0 - maxf(0.0, late - CALM) / (TEAR - CALM), KICK * (1.0 + level))
	elif late > TEAR:
		_drop(s, 0.0, KICK * 2.0)


## Ein Tank ist weg. Der Ruck kommt abwechselnd von links und rechts.
func _drop(s, value: float, kick: float) -> void:
	drops.append(clampf(value, 0.0, 1.0))
	om += kick * unrest() * side * (1.0 if dropped % 2 == 0 else -1.0) / sqrt(mass)
	dropped += 1
	level = 1.0
	late = 0.0
	lock = LOCK
	s.events.append("launch_drop")
	if dropped < tanks:
		return
	var timing: float = drops.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / tanks
	_score(s, timing * (0.4 + 0.6 * held / shed_time))       # neben dem Kurs hilft auch der beste Moment nicht
	phase = "fertig"
	s.outcome = "away"
	s.events.append("launch_away")
	if joint != null and joint.owner == self:
		joint.end("Das Sternenschiff ist unterwegs.")


## Setzt das Schiff dorthin, wo es über der Erde ist: auf eine Kreisbahn, von der es immer weiter nach außen steigt.
func _follow(s, dt: float) -> void:
	climb = y if phase == "ablegen" else climb + speed * dt
	look = lerp_angle(look, 0.0 if phase == "ablegen" else course, minf(1.0, dt * 1.5))
	var r: float = s.RADIUS[s.ERDE] + HEIGHT + climb
	var around: float = sqrt(s.MU[s.ERDE] / r)
	var a: float = atan2(s.y, s.x) - around / r * dt
	var rise := vy if phase == "ablegen" else speed
	s.x = r * cos(a)
	s.y = r * sin(a)
	s.vx = cos(a) * rise + sin(a) * around
	s.vy = sin(a) * rise - cos(a) * around
	s.ang = wrapf(a - head, -PI, PI)
	s.om = 0.0
	s.throttle = 0.0 if phase == "ablegen" or waiting else throttle
	s.thrust_now = s.throttle * 200.0 * power


## Auf Kurs steht das Schiff im Bild aufrecht.
func up(s) -> float:
	return wrapf(atan2(s.y, s.x) - look, -PI, PI)


# --- Anzeige ---------------------------------------------------------------------------

## Was Anzeige und Tests brauchen. off in Grad nach rechts, speed und slide in m/s, left und right in Metern (INF = im Freien),
## helped = die zweite Person hat den Antrieb, energy = ihre Verteilung von -1 (Antrieb) bis 1 (Steuerung),
## way = Anteil des Wegs aus dem Dock, wear = Schaden bis jetzt, on_course = so viel vom Schub zählt gerade, tear = Sekunden, bis der Tank abreißt.
func reading() -> Dictionary:
	var free := room()
	return {"phase": phase, "waiting": waiting, "wait": maxf(0.0, WAIT - clock) if waiting else 0.0,
		"speed": Vector2(vx, vy).length() if phase == "ablegen" else speed, "slide": vx, "left": free[0], "right": free[1],
		"way": clampf(y / (length + MOUTH), 0.0, 1.0), "tilt": rad_to_deg(head), "wear": wear,
		"off": rad_to_deg(off()), "on_course": on_course(), "throttle": throttle, "fuel": fuel,
		"tank": level, "tanks_left": tanks - dropped, "late": late, "tear": TEAR - late, "helped": helped(), "energy": energy}


## Mit einer Stelle hinter dem Komma.
static func _number(v: float) -> String:
	return ("%.1f" % maxf(0.0, v)).replace(".", ",")


## Ansage des Transferrechners. Er sagt nur, was zu tun ist.
func plan(s) -> Array:
	if s.busy != self:
		return []
	var r := reading()
	var two := helped()
	var other := "Spieler %d" % (2 - pilot)
	if phase == "ablegen":
		if waiting:
			if two:
				return ["%s löst die Klammern" % other, "Dann in der Mitte halten, %s gibt Schub" % other, true]
			return ["Stufentaste: Klammern lösen", "Dann langsam hinaus, höchstens %d m/s" % int(FAST), true]
		var tight: float = minf(r["left"], r["right"])
		var where := "Platz links %s m, rechts %s m" % [_number(r["left"]), _number(r["right"])] if tight < INF else "Der Weg ist frei"
		return [("Zu schnell, %s muss bremsen!" % other if two else "Zu schnell, bremsen!") if r["speed"] > FAST else "Ohne Stoß aus dem Dock", "%s, Tempo %s m/s" % [where, _number(r["speed"])], r["speed"] > FAST or tight < 1.5]
	var steer := "Auf Kurs" if absf(r["off"]) <= TRUE else "%d° nach %s drehen" % [roundi(absf(r["off"])), "links" if r["off"] > 0.0 else "rechts"]
	if waiting:
		return [("Auf Kurs. %s zündet" % other if two else "Auf Kurs. Stufentaste: zünden") if absf(r["off"]) <= TRUE else steer, "Zündet von allein in %d s" % ceili(r["wait"]), absf(r["off"]) <= TRUE]
	if phase == "brennen":
		return [steer, "Schub %d %%, noch %d %% im Haupttank" % [roundi(throttle * 100.0), ceili(fuel * 100.0)], absf(r["off"]) > TRUE]
	if level <= 0.0:
		return ["Tank leer: %s wirft ab" % other if two else "Tank leer: Stufentaste!", steer, true]
	return ["Tank %d von %d: noch %d %%" % [dropped + 1, tanks, ceili(level * 100.0)], steer, absf(r["off"]) > TRUE]


# --- Danach ------------------------------------------------------------------------------

## Note einer Phase: 1 sehr gut, 0 geschafft, -1 misslungen oder nicht geflogen.
func grade(what: String) -> int:
	var v: float = scores.get(what, 0.0)
	return 1 if v >= GOOD else (0 if v >= FAIR else -1)


## Was der Flug am Schiff ändert, passend für add_bonus(): Teil -> +1, 0 oder −1.
func bonus() -> Dictionary:
	var out := {}
	for p in PHASES:
		out[INFO[p]["part"]] = grade(p)
	return out


## Bucht die Noten ins Sternenschiff, einmal. Wer den Flug vorher beendet, bekommt für den Rest die schlechteste.
func result(_s, view) -> Array:
	if status.is_empty() or booked:
		return []
	booked = true
	var home = view.camp.team.projects["starship"]
	var out: Array = []
	for p in PHASES:
		var g := grade(p)
		if home.departed.is_empty():
			home.add_bonus(INFO[p]["part"], g)
		out.append([INFO[p]["name"], "%s, %s %s" % [["misslungen", "geschafft", "sehr gut"][g + 1], INFO[p]["label"], ["−1", "bleibt gleich", "+1"][g + 1]]])
	return out
