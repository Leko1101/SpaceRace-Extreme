extends "res://scripts/challenges/challenge.gd"
## Greifarm: Große Module sind schwer. Eine Person fliegt das Schiff vor den Andockplatz und hält es still, die andere fängt das
## Modul am Griff und zieht es hinein. Beides ist Handarbeit. Allein geht es auch, mit einem Schiff, das träge reagiert.
##
## Angedockt wird nach denselben Regeln wie immer, siehe scripts/docking.gd: Der Arm zieht nur am Schiff, er setzt nichts selbst ab.
## Welche Module groß sind, sagt big() in projects/station.gd.
##
## Gerechnet wird im Bild des Arms: Null ist der Andockplatz, x geht an der Station entlang nach rechts, y von ihr weg, in Metern.

const Docking = preload("res://scripts/docking.gd")

const READY := true
const ROLE := {"id": "arm", "name": "Greifarm", "text": "Fangt den goldenen Griff und zieht das Modul in den Rahmen. Sanft, sonst stoßt ihr es weg.",
	"keys": [["turn", "Schulter"], ["thr", "strecken, beugen"], ["payload", "Greifer"], ["hold", "halten: feinfühlig"]]}

const BASE := Vector2(-4.0, 0.0)     # hier sitzt der Arm, links neben dem Platz
const UPPER := 12.0                  # Länge von der Schulter zum Ellbogen
const LOWER := 11.0                  # und vom Ellbogen zum Greifer
const SHOULDER := Vector2(0.1, 3.0)  # Anschläge der Schulter im Bogenmaß, 0 zeigt nach rechts
const ELBOW := Vector2(-2.8, -0.15)  # und des Ellbogens, 0 heißt gestreckt
const PARKED := Vector2(2.8, -2.75)  # zusammengefaltet neben dem Platz
const FAST := 0.3                    # Tempo eines Gelenks in rad/s
const FINE := 0.06                   # mit gehaltener Taste
const LOADED := 0.35                 # so viel davon bleibt mit einem Modul am Greifer
const INERTIA := 0.45                # so schnell ändert ein Gelenk sein Tempo, in rad/s²
const CATCH := 1.0                   # so nah muss der Greifer dem Griff sein, in Metern
const TOUCH := 0.5                   # ab hier berührt er ihn auch offen
const GENTLE := 0.8                  # schneller stößt er das Modul weg, in m/s
const OPEN := 2.5                    # so lange braucht er, bis er wieder offen ist, in Sekunden
const FIRM := 1.0                    # so lange nach dem Zugreifen öffnet ihn kein zweiter Druck, in Sekunden
const PULL := 0.3                    # so stark zieht er höchstens, in m/s²: kaum mehr, als die Düsen bei vollem Schub schaffen
const SLIP := 2.2                    # so weit gibt er nach, dann rutscht das Modul ab, in Metern

var joint
var pilot := 0
var big := Callable()                # fragt die Station: big(uid) -> bool
var shoulder := PARKED.x
var elbow := PARKED.y
var speed := Vector2.ZERO            # Tempo beider Gelenke in rad/s
var grip := false                    # das Modul hängt am Greifer
var shut := 0.0                      # so lange zählt kein Druck: nach einem Fehlgriff geht er erst wieder auf
var touched := false                 # jeder Stoß zählt einmal
var misses := 0


## Der Anflug mit einem großen Modul: dieselben Regeln, aber das Schiff ist schwer. Dicht vor der Station wirft das breite Modul den
## Strahl der Düsen zurück: Seitlich schieben dreht das Schiff mit, und die Lageregelung bremst eine Drehung kaum noch.
## Wer allein andockt, muss dort durch, und das Modul muss genauer sitzen als ein kleines. Zu zweit bleibt das Schiff davor
## stehen: Der Arm führt das Modul, dann gelten die gewohnten Grenzen.
class Load extends "res://scripts/docking.gd":
	const WEAK := 0.5                # so viel Schub bleibt
	const LAZY := 0.5                # so viel Drehkraft bleibt
	const CALM := 0.1                # so viel davon hat die Lageregelung, wenn niemand lenkt
	const NOD := 0.25                # so stark dreht seitliches Schieben mit, in rad/s²
	const SWIRL := Vector2(7.0, 12.0)# voll zu spüren und noch gar nicht zu spüren, in Metern vor dem Platz
	const OFF := 0.6                 # ohne Arm: so nah muss die Modulkante dem Platz kommen, in Metern
	const SLOW := 0.5                # höchstens so schnell, in m/s
	const TILT := 5.0                # höchstens so schief, in Grad
	var held := false                # am Greifer dreht sich das Modul mit der Station

	func _init(from: Docking) -> void:
		super({"uid": from.uid, "port": from.port, "normal": from.normal, "boxes": from.boxes, "spin": rad_to_deg(from.spin)}, from.length - Station.CELL, 0.0, 0.0, from.turn)
		x = from.x
		y = from.y
		vx = from.vx
		vy = from.vy
		ang = from.ang

	func step(dt: float, forward: float, side: float, rot: float) -> void:
		var before := om
		var wish := follow
		follow = follow or held
		super.step(dt, forward * WEAK, side * WEAK, rot)
		follow = wish
		if held or crashed:
			return
		if docked and not neat():
			docked = false
			_collide()
		if docked or crashed:
			return
		var rough := swirl()
		var hold := LAZY if absf(rot) > 0.05 else lerpf(LAZY, CALM, rough)
		var less := (before - om) * (1.0 - hold) + side * NOD * rough * dt
		om += less
		ang = wrapf(ang + less * dt, -PI, PI)

	## Sitzt das Modul so genau, dass es ohne Arm einrastet?
	func neat() -> bool:
		var r := reading()
		return r["far"] <= OFF and r["speed"] <= SLOW and absf(r["tilt"]) <= TILT

	## Wie stark die Station den Strahl gerade zurückwirft, 0 bis 1.
	func swirl() -> float:
		return 1.0 - smoothstep(SWIRL.x, SWIRL.y, tip().distance_to(port_now()))

	## Der Griff sitzt mitten auf dem Modul.
	func handle() -> Vector2:
		return to_arm(_middle())

	func _middle() -> Vector2:
		return Vector2(x, y) + Vector2.from_angle(ang) * (length - Station.CELL) * 0.5

	## Tempo des Griffs gegenüber der Station.
	func handle_speed() -> Vector2:
		var out := normal.rotated(turn)
		var v := _speed_at(_middle())
		return Vector2(v.dot(out.orthogonal()), v.dot(out))

	## Ändert das Tempo des Schiffs.
	func shove(by: Vector2) -> void:
		var v := from_arm(by) - port_now()
		vx += v.x
		vy += v.y

	## Vom Raum um die Station ins Bild des Arms und zurück.
	func to_arm(p: Vector2) -> Vector2:
		var out := normal.rotated(turn)
		return Vector2((p - port_now()).dot(out.orthogonal()), (p - port_now()).dot(out))

	func from_arm(p: Vector2) -> Vector2:
		var out := normal.rotated(turn)
		return port_now() + out.orthogonal() * p.x + out * p.y


## Stellt sich vor das Andocken: Bei großen Modulen kommt erst der Arm dran, sonst merkt niemand etwas von ihm.
func begin(s, view) -> void:
	joint = view.joint
	pilot = view.player
	big = view.camp.team.station.big
	var all: Dictionary = s.challenges.duplicate()
	s.challenges.clear()
	for k in all:
		if k == "docking":
			s.challenges["arm"] = self
		if k != "arm":
			s.challenges[k] = all[k]


func arrive(s, id: String) -> bool:
	var uid: String = s.find_payload("modul")
	if id != "station" or uid == "" or not big.is_valid() or not big.call(uid) or not s.challenges["docking"].arrive(s, id):
		return false
	s.docking = Load.new(s.docking)
	s.busy = self
	shoulder = PARKED.x
	elbow = PARKED.y
	speed = Vector2.ZERO
	_let_go(s, 0.0)
	s.events.append("arm_ruf")
	return true


func up(s) -> float:
	return s.dock_up


## Fliegen und Andocken rechnet weiter docking.gd. Hier wird nur gerufen und aufgeräumt.
func step(s, dt: float) -> void:
	joint.offer(pilot, self, s, ROLE)
	if grip and not joint.helping(pilot):
		_let_go(s, OPEN)
	s.challenges["docking"].step(s, dt)
	if s.outcome != "":
		s.busy = s.challenges["docking"]     # dort steht, warum das Schiff verloren ist
	elif s.docking == null:
		s.busy = null
		if joint.pilot == pilot and joint.role["id"] == ROLE["id"]:
			joint.end("Das Modul sitzt. Gut gefangen!" if grip else "Spieler %d fliegt weiter." % (pilot + 1), true)
		grip = false


func assist(s, hand: Dictionary, dt: float) -> void:
	var d: Load = s.docking
	if d == null or s.outcome != "":
		return
	_move(hand, dt)
	shut = maxf(0.0, shut - dt)
	var gap := tip() - d.handle()
	var rush := tip_speed() - d.handle_speed()
	if grip:
		d.shove((gap * 1.5 + rush * 2.0).limit_length(PULL) * dt)
		if hand["payload"] and shut <= 0.0 or gap.length() > SLIP:
			_let_go(s, OPEN)
			s.events.append("arm_ab")
		return
	if gap.length() > CATCH:
		touched = false
	var close: bool = hand["payload"] and shut <= 0.0
	if close and gap.length() <= CATCH and rush.length() <= GENTLE:
		grip = true
		shut = FIRM
		d.held = true
		s.events.append("arm_fest")
		return
	if close:
		shut = OPEN
		misses += 1
		s.events.append("arm_leer")
	if gap.length() < (CATCH if close else TOUCH) and rush.length() > GENTLE and not touched:
		touched = true
		d.shove(rush * 0.4)
		s.events.append("arm_stoss")


## Beide Gelenke haben Schwung: Sie laufen langsam an und langsam aus. Am Anschlag ist Schluss.
func _move(hand: Dictionary, dt: float) -> void:
	var top := (FINE if hand["strafe"] else FAST) * (LOADED if grip else 1.0)
	speed.x = move_toward(speed.x, -hand["turn"] * top, INERTIA * dt)
	speed.y = move_toward(speed.y, hand["thrust"] * top, INERTIA * dt)
	var a := shoulder + speed.x * dt
	var b := elbow + speed.y * dt
	shoulder = clampf(a, SHOULDER.x, SHOULDER.y)
	elbow = clampf(b, ELBOW.x, ELBOW.y)
	if shoulder != a:
		speed.x = 0.0
	if elbow != b:
		speed.y = 0.0


func _let_go(s, wait: float) -> void:
	grip = false
	shut = wait
	touched = true
	if s.docking != null:
		s.docking.held = false


## Ellbogen und Greifer.
func knee() -> Vector2:
	return BASE + Vector2.from_angle(shoulder) * UPPER


func tip() -> Vector2:
	return knee() + Vector2.from_angle(shoulder + elbow) * LOWER


func tip_speed() -> Vector2:
	var a := tip() - BASE
	var b := tip() - knee()
	return Vector2(-a.y, a.x) * speed.x + Vector2(-b.y, b.x) * speed.y


## So weit kommt der Greifer von der Schulter weg.
static func span() -> float:
	return sqrt(UPPER * UPPER + LOWER * LOWER + 2.0 * UPPER * LOWER * cos(ELBOW.y))


## Was beide wissen müssen: Abstand zum Griff, Tempo dazwischen, ist er in Reichweite, ruhig genug, zu greifen?
func reading(d: Load) -> Dictionary:
	var far := (tip() - d.handle()).length()
	var rush := (tip_speed() - d.handle_speed()).length()
	return {"far": far, "rush": rush, "drift": d.handle_speed().length(), "reach": (d.handle() - BASE).length() <= span() - 0.5, "ready": far <= CATCH and rush <= GENTLE and shut <= 0.0}
